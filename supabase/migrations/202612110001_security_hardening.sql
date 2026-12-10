-- CivilConnect Migration 202612110001: Comprehensive Security Hardening
-- Fixes:
--   - Function search_path pinning and client grant hygiene (CWE-426, CWE-862)
--   - Super Admin-only permission separation & final Super Admin protection (CWE-269)
--   - Single active admin invitation constraint & hijack-safe acceptance
--   - Server-side rate limiting table/RPC & job-start OTP salted hash + lockout tracking
--   - Strict booking state transition enforcement (including CANCELLED_BY_* enum values)
--   - Ledger/audit/consent append-only immutability triggers & over-refund guard
--   - Dues settlement stale-amount refresh & non-negative dues constraint
--   - Counterparty profile PII isolation, worker bank-column restrictions & Storage RLS

-- 1. Align booking_status enum with existing mobile/admin/cancellation workflows
ALTER TYPE public.booking_status ADD VALUE IF NOT EXISTS 'CANCELLED_BY_CUSTOMER';
ALTER TYPE public.booking_status ADD VALUE IF NOT EXISTS 'CANCELLED_BY_WORKER';
ALTER TYPE public.booking_status ADD VALUE IF NOT EXISTS 'CANCELLED_BY_ADMIN';

-- 2. Pin search_path on all legacy SECURITY DEFINER and trigger functions
ALTER FUNCTION public.verify_ledger_transaction_balance(UUID) SET search_path = '';
ALTER FUNCTION public.update_labor_cash_exposure(UUID, BIGINT, BIGINT) SET search_path = '';
ALTER FUNCTION public.handle_booking_state_transition() SET search_path = '';
ALTER FUNCTION public.find_nearby_eligible_pros(DOUBLE PRECISION, DOUBLE PRECISION, UUID, INT, INT)
  SET search_path = public, extensions;
ALTER FUNCTION public.check_worker_exists(TEXT, TEXT) SET search_path = '';
ALTER FUNCTION public.trig_labor_kyc_approved_notify() SET search_path = '';

-- Restrict unauthenticated user enumeration on check_worker_exists
REVOKE ALL ON FUNCTION public.check_worker_exists(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_worker_exists(TEXT, TEXT) TO authenticated, service_role;

-- Remove account suspension-status disclosure from pre-login email lookup
CREATE OR REPLACE FUNCTION public.lookup_login_email(p_email TEXT)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(
    (
      SELECT jsonb_build_object(
        'exists', TRUE,
        'role', CASE WHEN p.role::text IN ('customer', 'worker') THEN p.role::text ELSE 'restricted' END
      )
      FROM public.profiles p
      WHERE LOWER(p.email) = LOWER(TRIM(p_email))
      LIMIT 1
    ),
    jsonb_build_object('exists', FALSE)
  );
$$;
REVOKE ALL ON FUNCTION public.lookup_login_email(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_login_email(TEXT) TO anon, authenticated, service_role;

-- 3. Service-role Rate Limiting Buckets & Atomic Check Helper
CREATE TABLE IF NOT EXISTS public.rate_limit_buckets (
  bucket_key TEXT PRIMARY KEY,
  window_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  request_count INT NOT NULL DEFAULT 1,
  locked_until TIMESTAMPTZ
);

ALTER TABLE public.rate_limit_buckets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.rate_limit_buckets FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.consume_rate_limit(
  p_bucket_key TEXT,
  p_max_requests INT,
  p_window_seconds INT,
  p_lockout_seconds INT DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now TIMESTAMPTZ := NOW();
  v_row public.rate_limit_buckets;
  v_locked_until TIMESTAMPTZ := NULL;
BEGIN
  IF NULLIF(TRIM(p_bucket_key), '') IS NULL OR p_max_requests <= 0 OR p_window_seconds <= 0 THEN
    RAISE EXCEPTION 'Invalid rate limit configuration';
  END IF;

  INSERT INTO public.rate_limit_buckets (bucket_key, window_started_at, request_count, locked_until)
  VALUES (p_bucket_key, v_now, 1, NULL)
  ON CONFLICT (bucket_key) DO NOTHING;

  SELECT * INTO STRICT v_row
  FROM public.rate_limit_buckets
  WHERE bucket_key = p_bucket_key
  FOR UPDATE;

  IF v_row.locked_until IS NOT NULL AND v_row.locked_until > v_now THEN
    RETURN jsonb_build_object(
      'allowed', FALSE,
      'retry_after_seconds', CEIL(EXTRACT(EPOCH FROM (v_row.locked_until - v_now)))::INT
    );
  END IF;

  IF v_row.window_started_at + MAKE_INTERVAL(secs => p_window_seconds) <= v_now THEN
    UPDATE public.rate_limit_buckets
    SET window_started_at = v_now, request_count = 1, locked_until = NULL
    WHERE bucket_key = p_bucket_key;
    RETURN jsonb_build_object('allowed', TRUE, 'remaining', GREATEST(0, p_max_requests - 1));
  END IF;

  IF v_row.request_count >= p_max_requests THEN
    IF p_lockout_seconds > 0 THEN
      v_locked_until := v_now + MAKE_INTERVAL(secs => p_lockout_seconds);
    END IF;
    UPDATE public.rate_limit_buckets
    SET request_count = v_row.request_count + 1, locked_until = COALESCE(v_locked_until, v_row.locked_until)
    WHERE bucket_key = p_bucket_key;

    RETURN jsonb_build_object(
      'allowed', FALSE,
      'retry_after_seconds', GREATEST(1, COALESCE(
        CEIL(EXTRACT(EPOCH FROM (v_locked_until - v_now)))::INT,
        CEIL(EXTRACT(EPOCH FROM ((v_row.window_started_at + MAKE_INTERVAL(secs => p_window_seconds)) - v_now)))::INT
      ))
    );
  END IF;

  UPDATE public.rate_limit_buckets
  SET request_count = v_row.request_count + 1
  WHERE bucket_key = p_bucket_key;

  RETURN jsonb_build_object('allowed', TRUE, 'remaining', GREATEST(0, p_max_requests - (v_row.request_count + 1)));
END;
$$;

REVOKE ALL ON FUNCTION public.consume_rate_limit(TEXT, INT, INT, INT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_rate_limit(TEXT, INT, INT, INT) TO service_role;

-- 4. Salted Job-Start OTP Lockout Columns & Strict Booking State Transition Trigger
ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS start_otp_salt TEXT,
  ADD COLUMN IF NOT EXISTS start_otp_attempts INT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS start_otp_locked_until TIMESTAMPTZ;

CREATE OR REPLACE FUNCTION public.handle_booking_state_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_from TEXT := COALESCE(OLD.status::text, '');
  v_to TEXT := COALESCE(NEW.status::text, '');
  v_allowed BOOLEAN := FALSE;
  v_has_other_active_job BOOLEAN;
BEGIN
  IF OLD.status IS NOT NULL AND v_from <> v_to THEN
    IF v_from IN ('CLOSED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN', 'EXPIRED') THEN
      RAISE EXCEPTION 'Cannot modify booking in terminal status %', v_from;
    END IF;

    v_allowed := CASE v_from
      WHEN 'REQUESTED' THEN v_to IN ('ACCEPTED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN', 'EXPIRED')
      WHEN 'ACCEPTED' THEN v_to IN ('ON_THE_WAY', 'ARRIVED', 'REQUESTED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN')
      WHEN 'ON_THE_WAY' THEN v_to IN ('ARRIVED', 'REQUESTED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN')
      WHEN 'ARRIVED' THEN v_to IN ('IN_PROGRESS', 'REQUESTED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN')
      WHEN 'IN_PROGRESS' THEN v_to IN ('WORK_DONE', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'WORK_DONE' THEN v_to IN ('AMOUNT_PENDING_APPROVAL', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'AMOUNT_PENDING_APPROVAL' THEN v_to IN ('APPROVED', 'PAYMENT_PENDING', 'DISPUTED', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'APPROVED' THEN v_to IN ('PAYMENT_PENDING', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'DISPUTED' THEN v_to IN ('AMOUNT_PENDING_APPROVAL', 'PAYMENT_PENDING', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'PAYMENT_PENDING' THEN v_to IN ('PAID', 'CLOSED', 'CANCELLED', 'CANCELLED_BY_ADMIN')
      WHEN 'PAID' THEN v_to = 'CLOSED'
      ELSE FALSE
    END;

    IF NOT v_allowed THEN
      RAISE EXCEPTION 'Invalid booking transition from % to %', v_from, v_to;
    END IF;

    INSERT INTO public.booking_status_history (
      booking_id, from_status, to_status, changed_by, reason, created_at
    ) VALUES (
      NEW.id, OLD.status, NEW.status, auth.uid(), 'State transition triggered', NOW()
    );

    IF NEW.labor_id IS NOT NULL THEN
      IF v_to IN ('ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS') THEN
        SELECT EXISTS(
          SELECT 1 FROM public.bookings b
          WHERE b.labor_id = NEW.labor_id
            AND b.id <> NEW.id
            AND b.status::text IN ('ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS')
        ) INTO v_has_other_active_job;

        IF v_has_other_active_job THEN
          RAISE EXCEPTION 'Worker % already has an active in-progress job', NEW.labor_id;
        END IF;

        UPDATE public.labor_profiles
        SET is_occupied = TRUE, updated_at = NOW()
        WHERE id = NEW.labor_id;

      ELSIF v_to IN ('REQUESTED', 'WORK_DONE', 'PAID', 'CLOSED', 'CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN', 'EXPIRED') THEN
        SELECT EXISTS(
          SELECT 1 FROM public.bookings b
          WHERE b.labor_id = NEW.labor_id
            AND b.id <> NEW.id
            AND b.status::text IN ('ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS')
        ) INTO v_has_other_active_job;

        IF NOT v_has_other_active_job THEN
          UPDATE public.labor_profiles
          SET is_occupied = FALSE,
              completed_jobs_count = CASE
                WHEN v_to IN ('PAID', 'CLOSED') AND v_from NOT IN ('PAID', 'CLOSED')
                THEN completed_jobs_count + 1
                ELSE completed_jobs_count
              END,
              updated_at = NOW()
          WHERE id = NEW.labor_id;
        END IF;
      END IF;
    END IF;
  END IF;

  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- 5. Reserve Super Admin-Only Permissions & Protect Final Active Super Admin
ALTER TABLE public.permissions
  ADD COLUMN IF NOT EXISTS super_admin_only BOOLEAN NOT NULL DEFAULT FALSE;

UPDATE public.permissions
SET super_admin_only = code IN (
  'admins.manage',
  'permissions.manage',
  'settings.manage',
  'financials.refund',
  'dues.manage',
  'audit.view'
);

DELETE FROM public.admin_permissions ap
USING public.permissions p
WHERE ap.permission = p.code
  AND p.super_admin_only = TRUE;

CREATE OR REPLACE FUNCTION public.enforce_admin_permission_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_super_only BOOLEAN;
  v_role TEXT;
BEGIN
  SELECT super_admin_only INTO v_super_only
  FROM public.permissions WHERE code = NEW.permission;
  IF COALESCE(v_super_only, FALSE) THEN
    RAISE EXCEPTION 'Permission % is reserved strictly for Super Admin', NEW.permission;
  END IF;

  SELECT role::text INTO v_role FROM public.profiles WHERE id = NEW.admin_id;
  IF v_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Target user must hold admin role';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_admin_permission_assignment ON public.admin_permissions;
CREATE TRIGGER trg_enforce_admin_permission_assignment
  BEFORE INSERT OR UPDATE ON public.admin_permissions
  FOR EACH ROW EXECUTE FUNCTION public.enforce_admin_permission_assignment();

CREATE OR REPLACE FUNCTION public.manage_admin(target uuid, active boolean, permissions text[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_invalid INT;
  v_reserved TEXT;
BEGIN
  IF NOT public.is_admin() OR target = auth.uid() THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  SELECT COUNT(*) INTO v_invalid
  FROM UNNEST(COALESCE(permissions, '{}'::TEXT[])) AS req(code)
  WHERE NOT EXISTS (SELECT 1 FROM public.permissions p WHERE p.code = req.code);

  IF v_invalid > 0 THEN
    RAISE EXCEPTION 'Unknown permission code supplied';
  END IF;

  SELECT req.code INTO v_reserved
  FROM UNNEST(COALESCE(permissions, '{}'::TEXT[])) AS req(code)
  JOIN public.permissions p ON p.code = req.code
  WHERE p.super_admin_only = TRUE
  LIMIT 1;

  IF v_reserved IS NOT NULL THEN
    RAISE EXCEPTION 'Permission % is reserved strictly for Super Admin', v_reserved;
  END IF;

  UPDATE public.profiles
  SET is_active = active, updated_at = NOW()
  WHERE id = target AND role = 'admin';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Administrator required';
  END IF;

  DELETE FROM public.admin_permissions WHERE admin_id = target;
  IF COALESCE(ARRAY_LENGTH(permissions, 1), 0) > 0 THEN
    INSERT INTO public.admin_permissions (admin_id, permission)
    SELECT DISTINCT target, UNNEST(permissions);
  END IF;

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, new_data)
  VALUES (
    auth.uid(),
    'set_permissions',
    'administrator',
    target::text,
    jsonb_build_object('active', active, 'permissions', COALESCE(permissions, '{}'::TEXT[]))
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.protect_final_super_admin()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_remaining INT;
BEGIN
  IF OLD.role::text = 'super_admin' AND OLD.is_active = TRUE THEN
    IF TG_OP = 'DELETE' OR NEW.role::text <> 'super_admin' OR NEW.is_active = FALSE THEN
      SELECT COUNT(*) INTO v_remaining
      FROM public.profiles
      WHERE role::text = 'super_admin'
        AND is_active = TRUE
        AND id <> OLD.id;

      IF v_remaining < 1 THEN
        RAISE EXCEPTION 'Cannot remove, demote, or deactivate the final active Super Admin';
      END IF;
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_final_super_admin ON public.profiles;
CREATE TRIGGER trg_protect_final_super_admin
  BEFORE UPDATE OR DELETE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_final_super_admin();

-- 6. Harden Admin Invitations (single active per email, 48h validity, clean identity guard)
CREATE UNIQUE INDEX IF NOT EXISTS uq_admin_invitations_active_email
  ON public.admin_invitations (LOWER(email))
  WHERE accepted_at IS NULL AND revoked_at IS NULL;

CREATE OR REPLACE FUNCTION public.create_admin_invitation(address text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_email TEXT := LOWER(TRIM(COALESCE(address, '')));
  v_invitation UUID;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Access denied';
  END IF;
  IF v_email !~ '^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$' THEN
    RAISE EXCEPTION 'Invalid administrator email address';
  END IF;
  IF EXISTS (SELECT 1 FROM auth.users WHERE LOWER(email) = v_email)
     OR EXISTS (SELECT 1 FROM public.profiles WHERE LOWER(email) = v_email) THEN
    RAISE EXCEPTION 'Existing identity';
  END IF;

  INSERT INTO public.admin_invitations (email, invited_by, expires_at)
  VALUES (v_email, auth.uid(), NOW() + INTERVAL '48 hours')
  RETURNING id INTO v_invitation;

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, new_data)
  VALUES (auth.uid(), 'invite', 'administrator', v_invitation::text, jsonb_build_object('email', v_email));

  RETURN v_invitation;
END;
$$;

CREATE OR REPLACE FUNCTION public.accept_admin_invitation()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  invitation public.admin_invitations;
BEGIN
  SELECT i.* INTO STRICT invitation
  FROM public.admin_invitations i
  JOIN auth.users u ON u.id = i.recipient AND LOWER(u.email) = LOWER(i.email)
  WHERE i.recipient = auth.uid()
    AND i.accepted_at IS NULL
    AND i.revoked_at IS NULL
    AND i.expires_at > NOW()
    AND u.invited_at IS NOT NULL
    AND u.email_confirmed_at IS NOT NULL
    AND LENGTH(COALESCE(u.encrypted_password, '')) > 0
  FOR UPDATE OF i;

  IF EXISTS (
    SELECT 1 FROM public.bookings WHERE customer_id = auth.uid() OR labor_id = auth.uid()
  ) OR EXISTS (
    SELECT 1 FROM public.labor_profiles WHERE id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Existing customer or worker account cannot be promoted to administrator';
  END IF;

  UPDATE public.profiles
  SET role = 'admin', is_active = TRUE, updated_at = NOW()
  WHERE id = auth.uid() AND role = 'customer';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account conflict';
  END IF;

  DELETE FROM public.customer_profiles WHERE id = auth.uid();
  UPDATE public.admin_invitations SET accepted_at = NOW() WHERE id = invitation.id;

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id)
  VALUES (auth.uid(), 'accept_invite', 'administrator', invitation.id::text);
END;
$$;

-- 7. Financial Integrity: Non-Negative Dues, Refresh Stale Links, Over-Refund Guard, Append-Only Audit/Ledger
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.labor_profiles WHERE platform_dues_paise < 0) THEN
    RAISE EXCEPTION 'Negative platform_dues_paise rows exist and require manual audit before enforcing constraint';
  END IF;
END $$;

ALTER TABLE public.labor_profiles DROP CONSTRAINT IF EXISTS chk_platform_dues_non_negative;
ALTER TABLE public.labor_profiles
  ADD CONSTRAINT chk_platform_dues_non_negative CHECK (platform_dues_paise >= 0);

CREATE OR REPLACE FUNCTION public.begin_dues_payment(worker uuid)
RETURNS public.cash_settlements
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  due BIGINT;
  s public.cash_settlements;
BEGIN
  SELECT platform_dues_paise INTO STRICT due
  FROM public.labor_profiles
  WHERE id = worker
  FOR UPDATE;

  IF due <= 0 OR NOT public.worker_eligible(worker) THEN
    RAISE EXCEPTION 'Settlement unavailable';
  END IF;

  SELECT * INTO s
  FROM public.cash_settlements
  WHERE labor_id = worker
    AND status = 'pending'
    AND settlement_ref LIKE 'CC-%'
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF FOUND THEN
    IF s.amount_paise = due AND s.created_at > NOW() - INTERVAL '2 hours' THEN
      RETURN s;
    END IF;
    UPDATE public.cash_settlements
    SET status = 'failed'
    WHERE id = s.id;
  END IF;

  INSERT INTO public.cash_settlements (settlement_ref, labor_id, amount_paise)
  VALUES ('CC-' || gen_random_uuid(), worker, due)
  RETURNING * INTO s;

  RETURN s;
END;
$$;

CREATE OR REPLACE FUNCTION public.capture_dues_payment(ref text, link_id text, payment text, amount bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  s public.cash_settlements;
  v_current_dues BIGINT;
  tx UUID;
  clearing UUID;
  receivable UUID;
BEGIN
  SELECT * INTO STRICT s
  FROM public.cash_settlements
  WHERE settlement_ref = ref
  FOR UPDATE;

  IF s.amount_paise IS DISTINCT FROM amount
     OR s.provider_link_id IS DISTINCT FROM link_id
     OR NULLIF(TRIM(COALESCE(payment, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Settlement mismatch';
  END IF;

  IF s.status = 'captured' AND s.razorpay_payment_id = payment THEN
    RETURN;
  END IF;

  IF s.status <> 'pending' THEN
    RAISE EXCEPTION 'Settlement closed';
  END IF;

  SELECT platform_dues_paise INTO STRICT v_current_dues
  FROM public.labor_profiles
  WHERE id = s.labor_id
  FOR UPDATE;

  IF v_current_dues < amount THEN
    RAISE EXCEPTION 'Dues balance changed below settlement amount; reconcile before capture';
  END IF;

  SELECT id INTO STRICT clearing FROM public.ledger_accounts WHERE code = '1000';
  SELECT id INTO STRICT receivable FROM public.ledger_accounts WHERE code = '1100';

  INSERT INTO public.ledger_transactions (transaction_ref, transaction_type, actor_id, description)
  VALUES (ref, 'CASH_SETTLEMENT_DEPOSIT', s.labor_id, 'Platform dues settlement')
  RETURNING id INTO tx;

  INSERT INTO public.ledger_entries (transaction_id, account_id, debit_paise, credit_paise, labor_id)
  VALUES
    (tx, clearing, amount, 0, s.labor_id),
    (tx, receivable, 0, amount, s.labor_id);

  PERFORM public.verify_ledger_transaction_balance(tx);

  UPDATE public.labor_profiles
  SET
    platform_dues_paise = platform_dues_paise - amount,
    is_cash_locked = (platform_dues_paise - amount) >= cash_limit_paise,
    updated_at = NOW()
  WHERE id = s.labor_id;

  UPDATE public.cash_settlements
  SET status = 'captured', razorpay_payment_id = payment, settled_at = NOW()
  WHERE id = s.id;
END;
$$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_payments_captured_booking
  ON public.payments (booking_id)
  WHERE payment_status = 'captured';

CREATE OR REPLACE FUNCTION public.capture_booking_payment(
  booking uuid,
  worker uuid,
  gateway_order text,
  gateway_payment text,
  amount bigint
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  b public.bookings;
  q public.booking_quotes;
  p public.payments;
  tx UUID;
  cash BOOLEAN := (gateway_order IS NULL);
  dues BIGINT;
  line RECORD;
  account UUID;
BEGIN
  IF NOT cash THEN
    SELECT * INTO p
    FROM public.payments
    WHERE razorpay_order_id = gateway_order
       OR metadata ->> 'reference_id' = gateway_order
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Payment order not found';
    END IF;
    booking := p.booking_id;
  END IF;

  SELECT * INTO STRICT b FROM public.bookings WHERE id = booking FOR UPDATE;

  IF cash THEN
    IF b.labor_id IS DISTINCT FROM worker OR NOT public.worker_eligible(worker) THEN
      RAISE EXCEPTION 'Not assigned';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.payments
      WHERE booking_id = b.id AND payment_status = 'captured'
    ) THEN
      RETURN;
    END IF;
    SELECT * INTO STRICT q
    FROM public.booking_quotes
    WHERE booking_id = b.id AND status = 'approved';
  ELSE
    IF p.amount_paise <> amount OR p.currency <> 'INR' OR NULLIF(TRIM(COALESCE(gateway_payment, '')), '') IS NULL THEN
      RAISE EXCEPTION 'Amount or reference mismatch';
    END IF;
    IF p.payment_status = 'captured' AND p.razorpay_payment_id = gateway_payment THEN
      RETURN;
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.payments
      WHERE booking_id = b.id AND payment_status = 'captured' AND id <> p.id
    ) THEN
      RETURN;
    END IF;
    SELECT * INTO STRICT q
    FROM public.booking_quotes
    WHERE id = p.quote_id AND booking_id = b.id AND status = 'approved' AND total_customer_paise = amount;
  END IF;

  IF b.status::text <> 'PAYMENT_PENDING' THEN
    RAISE EXCEPTION 'Booking is not awaiting payment';
  END IF;

  dues := q.commission_paise + q.fixed_platform_fee_paise;

  IF cash THEN
    INSERT INTO public.payments (
      booking_id, quote_id, amount_paise, payment_method, payment_status,
      cash_collected_confirmed_by_worker, captured_at
    )
    VALUES (
      b.id, q.id, q.total_customer_paise, 'cash', 'captured', TRUE, NOW()
    )
    RETURNING * INTO p;

    PERFORM 1 FROM public.labor_profiles WHERE id = worker FOR UPDATE;
    PERFORM public.update_labor_cash_exposure(worker, dues, q.total_customer_paise);
  ELSE
    UPDATE public.payments
    SET payment_status = 'captured', captured_at = NOW(), razorpay_payment_id = gateway_payment
    WHERE id = p.id;
  END IF;

  INSERT INTO public.ledger_transactions (
    transaction_ref, transaction_type, booking_id, payment_id, description
  )
  VALUES (
    'TXN-' || p.id,
    (CASE WHEN cash THEN 'BOOKING_CASH_COLLECTED' ELSE 'BOOKING_ONLINE_PAYMENT' END)::public.journal_type,
    b.id,
    p.id,
    'Booking ' || b.booking_code
  )
  RETURNING id INTO tx;

  FOR line IN
    SELECT * FROM (VALUES
      (CASE WHEN cash THEN '1100' ELSE '1000' END, CASE WHEN cash THEN dues ELSE p.amount_paise END, 0::bigint),
      ('4000', 0, q.commission_paise),
      ('4100', 0, q.fixed_platform_fee_paise),
      ('2000', 0, CASE WHEN cash THEN 0 ELSE q.net_labor_paise END),
      ('2200', 0, CASE WHEN cash THEN 0 ELSE q.tax_paise END)
    ) AS lines(code, debit, credit)
    WHERE debit <> 0 OR credit <> 0
  LOOP
    SELECT id INTO STRICT account FROM public.ledger_accounts WHERE code = line.code;
    INSERT INTO public.ledger_entries (transaction_id, account_id, labor_id, customer_id, debit_paise, credit_paise)
    VALUES (
      tx,
      account,
      CASE WHEN line.code IN ('1100', '2000') THEN b.labor_id END,
      CASE WHEN line.code = '1000' THEN b.customer_id END,
      line.debit,
      line.credit
    );
  END LOOP;

  PERFORM public.verify_ledger_transaction_balance(tx);

  UPDATE public.bookings
  SET status = (CASE WHEN cash THEN 'CLOSED' ELSE 'PAID' END)::public.booking_status
  WHERE id = b.id;
END;
$$;

REVOKE ALL ON FUNCTION public.begin_dues_payment(UUID),
  public.capture_dues_payment(TEXT, TEXT, TEXT, BIGINT),
  public.capture_booking_payment(UUID, UUID, TEXT, TEXT, BIGINT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.begin_dues_payment(UUID),
  public.capture_dues_payment(TEXT, TEXT, TEXT, BIGINT),
  public.capture_booking_payment(UUID, UUID, TEXT, TEXT, BIGINT) TO service_role;

-- Reconcile refunds columns between 00002 (initiated_by) and 00006 (processed_by)
ALTER TABLE public.refunds
  ADD COLUMN IF NOT EXISTS processed_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS initiated_by UUID REFERENCES public.profiles(id);

-- Over-refund protection trigger
CREATE OR REPLACE FUNCTION public.enforce_refund_ceiling()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_payment public.payments;
  v_already_refunded BIGINT;
BEGIN
  SELECT * INTO STRICT v_payment
  FROM public.payments
  WHERE id = NEW.payment_id
  FOR UPDATE;

  IF v_payment.payment_status <> 'captured' THEN
    RAISE EXCEPTION 'Only captured payments can be refunded';
  END IF;

  IF NEW.amount_paise <= 0 THEN
    RAISE EXCEPTION 'Refund amount must be positive';
  END IF;

  SELECT COALESCE(SUM(r.amount_paise), 0) INTO v_already_refunded
  FROM public.refunds r
  WHERE r.payment_id = NEW.payment_id
    AND r.status IN ('pending', 'processed');

  IF v_already_refunded + NEW.amount_paise > v_payment.amount_paise THEN
    RAISE EXCEPTION 'Total refunds (% + %) exceed captured payment (%)',
      v_already_refunded, NEW.amount_paise, v_payment.amount_paise;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_refund_ceiling ON public.refunds;
CREATE TRIGGER trg_enforce_refund_ceiling
  BEFORE INSERT ON public.refunds
  FOR EACH ROW EXECUTE FUNCTION public.enforce_refund_ceiling();

-- Immutability trigger for audit logs, double-entry ledger, and consent records
CREATE OR REPLACE FUNCTION public.forbid_row_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Table % is append-only; % is prohibited', TG_TABLE_NAME, TG_OP;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_immutable_audit_logs ON public.audit_logs;
CREATE TRIGGER trg_immutable_audit_logs
  BEFORE UPDATE OR DELETE ON public.audit_logs
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_ledger_transactions ON public.ledger_transactions;
CREATE TRIGGER trg_immutable_ledger_transactions
  BEFORE UPDATE OR DELETE ON public.ledger_transactions
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_ledger_entries ON public.ledger_entries;
CREATE TRIGGER trg_immutable_ledger_entries
  BEFORE UPDATE OR DELETE ON public.ledger_entries
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

DROP TRIGGER IF EXISTS trg_immutable_consent_records ON public.consent_records;
CREATE TRIGGER trg_immutable_consent_records
  BEFORE UPDATE OR DELETE ON public.consent_records
  FOR EACH STATEMENT EXECUTE FUNCTION public.forbid_row_mutation();

-- 8. Row-Level Security, Column Privacy & Client Grant Hardening
-- 8a. Profiles: drop legacy broad policies & remove cross-user counterparty PII exposure
DROP POLICY IF EXISTS "Users can view their own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can view all active profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users can update their own profile" ON public.profiles;
DROP POLICY IF EXISTS "Authorized admins view profiles" ON public.profiles;
DROP POLICY IF EXISTS "Profiles select self or authorized admin" ON public.profiles;
DROP POLICY IF EXISTS "Profiles update self safe columns" ON public.profiles;

CREATE POLICY "Profiles select self or authorized admin"
  ON public.profiles FOR SELECT
  USING (
    id = auth.uid()
    OR public.can_admin('workers.view')
    OR public.can_admin('workers.review')
    OR public.can_admin('customers.view')
    OR public.can_admin('bookings.view')
    OR public.can_admin('support.view')
    OR public.can_admin('admins.manage')
    OR public.can_admin('audit.view')
    OR public.can_admin('dashboard.view')
  );

CREATE POLICY "Profiles update self safe columns"
  ON public.profiles FOR UPDATE
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- Restrict client DML on all privileged/financial tables explicitly
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON
  public.payments,
  public.ledger_accounts,
  public.ledger_transactions,
  public.ledger_entries,
  public.cash_settlements,
  public.labor_payouts,
  public.refunds,
  public.financial_adjustments,
  public.email_notifications,
  public.booking_status_history,
  public.booking_assignments,
  public.promo_codes,
  public.promo_redemptions,
  public.labor_services
FROM PUBLIC, anon, authenticated;

-- 8b. Protect raw worker banking columns via proper table-level revoke + column grant
REVOKE SELECT ON public.labor_profiles FROM PUBLIC, anon, authenticated;
GRANT SELECT (
  id, bio, experience_years, current_location, travel_radius_km,
  is_online, is_occupied, kyc_status, rating_avg, rating_count,
  bayesian_rating, completed_jobs_count, gross_cash_collected_paise,
  platform_dues_paise, cash_limit_paise, is_cash_locked, upi_id,
  application_status, review_reason, reviewed_at, created_at, updated_at
) ON public.labor_profiles TO authenticated;

-- 8c. Harden Worker Schedule, Leaves & Live Telemetry against unapproved workers
DROP POLICY IF EXISTS "Public view active labor availability" ON public.labor_availability;
DROP POLICY IF EXISTS "Laborers manage own availability" ON public.labor_availability;
DROP POLICY IF EXISTS "Workers view and manage own availability" ON public.labor_availability;
DROP POLICY IF EXISTS "Eligible workers insert own availability" ON public.labor_availability;
DROP POLICY IF EXISTS "Eligible workers update own availability" ON public.labor_availability;
DROP POLICY IF EXISTS "Eligible workers delete own availability" ON public.labor_availability;
CREATE POLICY "Workers view and manage own availability"
  ON public.labor_availability FOR SELECT
  USING (labor_id = auth.uid() OR public.can_admin('workers.view') OR public.can_admin('bookings.view'));
CREATE POLICY "Eligible workers insert own availability"
  ON public.labor_availability FOR INSERT
  WITH CHECK (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));
CREATE POLICY "Eligible workers update own availability"
  ON public.labor_availability FOR UPDATE
  USING (labor_id = auth.uid() AND public.worker_eligible(auth.uid()))
  WITH CHECK (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));
CREATE POLICY "Eligible workers delete own availability"
  ON public.labor_availability FOR DELETE
  USING (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));

DROP POLICY IF EXISTS "Laborers manage leaves" ON public.labor_leaves;
DROP POLICY IF EXISTS "Workers view own or admin views leaves" ON public.labor_leaves;
DROP POLICY IF EXISTS "Eligible workers insert leaves" ON public.labor_leaves;
DROP POLICY IF EXISTS "Eligible workers delete leaves" ON public.labor_leaves;
CREATE POLICY "Workers view own or admin views leaves"
  ON public.labor_leaves FOR SELECT
  USING (labor_id = auth.uid() OR public.can_admin('workers.view'));
CREATE POLICY "Eligible workers insert leaves"
  ON public.labor_leaves FOR INSERT
  WITH CHECK (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));
CREATE POLICY "Eligible workers delete leaves"
  ON public.labor_leaves FOR DELETE
  USING (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));

DROP POLICY IF EXISTS "Laborers insert live location" ON public.labor_live_location;
DROP POLICY IF EXISTS "Authorized view live location" ON public.labor_live_location;
DROP POLICY IF EXISTS "Eligible workers insert live location" ON public.labor_live_location;
DROP POLICY IF EXISTS "Self or admin view live location" ON public.labor_live_location;
CREATE POLICY "Eligible workers insert live location"
  ON public.labor_live_location FOR INSERT
  WITH CHECK (labor_id = auth.uid() AND public.worker_eligible(auth.uid()));
CREATE POLICY "Self or admin view live location"
  ON public.labor_live_location FOR SELECT
  USING (labor_id = auth.uid() OR public.can_admin('workers.view') OR public.can_admin('bookings.view'));

-- 8d. Immutable Consent Records & Authenticated Ratings Read & Promo Scoping
DROP POLICY IF EXISTS "Users view and submit consent" ON public.consent_records;
DROP POLICY IF EXISTS "Users select own consent" ON public.consent_records;
DROP POLICY IF EXISTS "Users insert own consent" ON public.consent_records;
CREATE POLICY "Users select own consent"
  ON public.consent_records FOR SELECT
  USING (user_id = auth.uid() OR public.can_admin('audit.view'));
CREATE POLICY "Users insert own consent"
  ON public.consent_records FOR INSERT
  WITH CHECK (user_id = auth.uid());
REVOKE UPDATE, DELETE ON public.consent_records FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Users manage own ratings" ON public.ratings;
DROP POLICY IF EXISTS "Authenticated read booking ratings" ON public.ratings;
CREATE POLICY "Authenticated read booking ratings"
  ON public.ratings FOR SELECT
  TO authenticated
  USING (
    customer_id = auth.uid()
    OR labor_id = auth.uid()
    OR public.can_admin('workers.view')
    OR public.can_admin('bookings.view')
  );

DROP POLICY IF EXISTS "Public view active promo codes" ON public.promo_codes;
DROP POLICY IF EXISTS "Authenticated view active promo codes" ON public.promo_codes;
CREATE POLICY "Authenticated view active promo codes"
  ON public.promo_codes FOR SELECT
  TO authenticated
  USING (
    (is_active = TRUE AND NOW() BETWEEN valid_from AND valid_until)
    OR public.can_admin('banners.manage')
  );

-- 8e. Fix support_tickets INSERT grants (allow optional user-owned booking_id) and block client UPDATE
REVOKE INSERT, UPDATE, DELETE ON public.support_tickets FROM PUBLIC, anon, authenticated;
GRANT INSERT (ticket_number, raised_by, booking_id, subject, description, category)
  ON public.support_tickets TO authenticated;
DROP POLICY IF EXISTS "Users manage own support tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "Users select own or admin views support tickets" ON public.support_tickets;
DROP POLICY IF EXISTS "Users insert own support tickets" ON public.support_tickets;
CREATE POLICY "Users select own or admin views support tickets"
  ON public.support_tickets FOR SELECT
  USING (
    raised_by = auth.uid()
    OR public.can_admin('support.view')
    OR public.can_admin('support.manage')
    OR public.can_admin('dashboard.view')
  );
CREATE POLICY "Users insert own support tickets"
  ON public.support_tickets FOR INSERT
  TO authenticated
  WITH CHECK (
    raised_by = auth.uid()
    AND (
      booking_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.bookings b
        WHERE b.id = support_tickets.booking_id
          AND (b.customer_id = auth.uid() OR b.labor_id = auth.uid())
      )
    )
  );

-- 8f. Secure Masked KYC Submission RPC (rejects raw 12-digit Aadhaar strings & placeholder URLs)
CREATE OR REPLACE FUNCTION public.submit_kyc_application(
  p_id_type TEXT,
  p_id_number_masked TEXT,
  p_front_url TEXT,
  p_back_url TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_type TEXT := LOWER(TRIM(COALESCE(p_id_type, '')));
  v_masked TEXT := UPPER(TRIM(COALESCE(p_id_number_masked, '')));
  v_front TEXT := TRIM(COALESCE(p_front_url, ''));
  v_back TEXT := NULLIF(TRIM(COALESCE(p_back_url, '')), '');
  v_kyc_id UUID;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.is_active = TRUE AND p.role = 'worker'
  ) THEN
    RAISE EXCEPTION 'Worker account required';
  END IF;

  IF v_type NOT IN ('aadhaar', 'pan', 'driving_license') THEN
    RAISE EXCEPTION 'Unsupported document type';
  END IF;

  -- Ensure full Aadhaar numbers are never stored in the database
  IF v_masked ~ '^\d{12}$' THEN
    RAISE EXCEPTION 'Full Aadhaar numbers cannot be stored; supply masked format XXXX-XXXX-1234';
  END IF;
  IF v_type = 'aadhaar' AND v_masked !~ '^X{4}-X{4}-\d{4}$' THEN
    RAISE EXCEPTION 'Invalid masked Aadhaar format (expected XXXX-XXXX-1234)';
  END IF;
  IF LENGTH(v_masked) < 4 OR LENGTH(v_masked) > 32 THEN
    RAISE EXCEPTION 'Invalid masked document identifier';
  END IF;

  IF v_front = '' OR v_front LIKE '%sample_doc%' OR (v_front NOT LIKE 'kyc-documents/%' AND v_front NOT LIKE 'https://%') THEN
    RAISE EXCEPTION 'Valid uploaded KYC document reference required';
  END IF;
  IF v_back IS NOT NULL AND (v_back LIKE '%sample_doc%' OR (v_back NOT LIKE 'kyc-documents/%' AND v_back NOT LIKE 'https://%')) THEN
    RAISE EXCEPTION 'Invalid back document reference';
  END IF;

  INSERT INTO public.labor_profiles (id) VALUES (auth.uid()) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.labor_kyc (
    labor_id, id_type, id_number_masked, id_document_front_url, id_document_back_url, status
  )
  VALUES (
    auth.uid(), v_type, v_masked, v_front, v_back, 'submitted'
  )
  RETURNING id INTO v_kyc_id;

  UPDATE public.labor_profiles
  SET kyc_status = 'submitted',
      application_status = CASE WHEN application_status IN ('draft', 'correction_required') THEN 'pending_review' ELSE application_status END,
      updated_at = NOW()
  WHERE id = auth.uid();

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, new_data)
  VALUES (
    auth.uid(),
    'submit_kyc',
    'labor_kyc',
    v_kyc_id::text,
    jsonb_build_object('id_type', v_type, 'id_number_masked', v_masked)
  );

  RETURN v_kyc_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_kyc_application(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_kyc_application(TEXT, TEXT, TEXT, TEXT) TO authenticated, service_role;

-- 9. Supabase Storage Buckets & Strict Object Policies (safe if storage schema absent in CI)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'storage' AND table_name = 'buckets') THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES
      ('kyc-documents', 'kyc-documents', FALSE, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']),
      ('booking-media', 'booking-media', FALSE, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp']),
      ('public-assets', 'public-assets', TRUE, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp'])
    ON CONFLICT (id) DO UPDATE SET
      public = EXCLUDED.public,
      file_size_limit = EXCLUDED.file_size_limit,
      allowed_mime_types = EXCLUDED.allowed_mime_types;

    DROP POLICY IF EXISTS "Workers upload own kyc docs" ON storage.objects;
    CREATE POLICY "Workers upload own kyc docs"
      ON storage.objects FOR INSERT TO authenticated
      WITH CHECK (
        bucket_id = 'kyc-documents'
        AND (storage.foldername(name))[1] = auth.uid()::text
        AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.is_active AND p.role = 'worker')
      );

    DROP POLICY IF EXISTS "Workers read own kyc docs" ON storage.objects;
    CREATE POLICY "Workers read own kyc docs"
      ON storage.objects FOR SELECT TO authenticated
      USING (
        bucket_id = 'kyc-documents'
        AND ((storage.foldername(name))[1] = auth.uid()::text OR public.is_admin())
      );

    DROP POLICY IF EXISTS "Participants manage own booking media" ON storage.objects;
    CREATE POLICY "Participants manage own booking media"
      ON storage.objects FOR ALL TO authenticated
      USING (
        bucket_id = 'booking-media'
        AND ((storage.foldername(name))[1] = auth.uid()::text OR public.can_admin('bookings.view'))
      )
      WITH CHECK (
        bucket_id = 'booking-media'
        AND (storage.foldername(name))[1] = auth.uid()::text
      );

    DROP POLICY IF EXISTS "Public read static assets" ON storage.objects;
    CREATE POLICY "Public read static assets"
      ON storage.objects FOR SELECT
      USING (bucket_id = 'public-assets');

    DROP POLICY IF EXISTS "Authorized admins manage public assets" ON storage.objects;
    CREATE POLICY "Authorized admins manage public assets"
      ON storage.objects FOR ALL TO authenticated
      USING (
        bucket_id = 'public-assets'
        AND (public.can_admin('catalog.manage') OR public.can_admin('banners.manage'))
      )
      WITH CHECK (
        bucket_id = 'public-assets'
        AND (public.can_admin('catalog.manage') OR public.can_admin('banners.manage'))
      );
  END IF;
END $$;
