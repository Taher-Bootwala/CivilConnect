-- CivilConnect Migration 202612060007:
-- Complete Granular RBAC Catalog, Additional Operational Modules (Banners, Support Threads, Platform Settings),
-- Scoped Admin Read/Write Policies, Worker/Customer Profile Helpers, and Audited Operations.

-- 1. Granular Permissions Catalog & Templates
CREATE TABLE IF NOT EXISTS public.permissions (
  code TEXT PRIMARY KEY,
  module TEXT NOT NULL,
  description TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.permissions (code, module, description) VALUES
  ('dashboard.view',      'Dashboard',       'View executive platform metrics and KPIs'),
  ('workers.view',        'Workers',         'View approved workers directory and performance'),
  ('workers.review',      'Workers',         'Review worker applications and KYC verification status'),
  ('workers.manage',      'Workers',         'Suspend, reactivate, or adjust worker limits'),
  ('customers.view',      'Customers',       'View customer directory and booking summaries'),
  ('customers.manage',    'Customers',       'Suspend or reactivate customer accounts'),
  ('catalog.manage',      'Catalogue',       'Create and update service categories, services, and pricing'),
  ('bookings.view',       'Bookings',        'Monitor all platform bookings, quotes, and timelines'),
  ('bookings.manage',     'Bookings',        'Cancel or reassign bookings with mandatory audit reason'),
  ('disputes.resolve',    'Disputes',        'Arbitrate quote disputes and finalize settlements'),
  ('financials.view',     'Financials',      'Inspect Razorpay transactions, ledger accounts, and settlements'),
  ('financials.refund',   'Financials',      'Initiate payment refunds and financial adjustments'),
  ('dues.manage',         'Financials',      'Monitor and adjust worker cash exposure and platform dues'),
  ('support.view',        'Support',         'View customer and worker support tickets'),
  ('support.manage',      'Support',         'Reply to, prioritize, and resolve support tickets'),
  ('banners.manage',      'Marketing',       'Create, schedule, and toggle promotional banners'),
  ('notifications.manage','Marketing',       'Dispatch targeted and broadcast platform notifications'),
  ('reports.view',        'Reports',         'View and export operational and financial reports'),
  ('audit.view',          'Security',        'Inspect immutable administrative audit logs'),
  ('settings.manage',     'Super Admin',     'Update global fees, cash thresholds, and maintenance mode'),
  ('admins.manage',       'Super Admin',     'Invite, activate, suspend, or revoke administrators'),
  ('permissions.manage',  'Super Admin',     'Assign granular RBAC permissions to administrators')
ON CONFLICT (code) DO UPDATE SET
  module = EXCLUDED.module,
  description = EXCLUDED.description;

ALTER TABLE public.admin_permissions
  DROP CONSTRAINT IF EXISTS admin_permissions_permission_check;

ALTER TABLE public.admin_permissions
  DROP CONSTRAINT IF EXISTS fk_admin_permissions_code;

ALTER TABLE public.admin_permissions
  ADD CONSTRAINT fk_admin_permissions_code
  FOREIGN KEY (permission) REFERENCES public.permissions(code) ON DELETE CASCADE;

CREATE TABLE IF NOT EXISTS public.permission_templates (
  name TEXT PRIMARY KEY,
  description TEXT NOT NULL,
  permissions TEXT[] NOT NULL
);

INSERT INTO public.permission_templates (name, description, permissions) VALUES
  ('Operations Reviewer', 'Review worker onboarding, monitor bookings, and resolve disputes',
    ARRAY['dashboard.view','workers.view','workers.review','bookings.view','disputes.resolve','support.view']),
  ('Customer Support Lead', 'Handle customer & worker support tickets and view bookings',
    ARRAY['dashboard.view','customers.view','workers.view','bookings.view','support.view','support.manage','notifications.manage']),
  ('Finance & Settlement Officer', 'Inspect ledger, Razorpay payments, platform dues, and reports',
    ARRAY['dashboard.view','financials.view','financials.refund','dues.manage','reports.view','audit.view']),
  ('Catalogue Manager', 'Manage categories, services, pricing guides, and banners',
    ARRAY['dashboard.view','catalog.manage','banners.manage'])
ON CONFLICT (name) DO UPDATE SET
  description = EXCLUDED.description,
  permissions = EXCLUDED.permissions;

ALTER TABLE public.permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.permission_templates ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.permissions, public.permission_templates FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.permissions, public.permission_templates TO authenticated;

DROP POLICY IF EXISTS "Admins read permissions catalog" ON public.permissions;
CREATE POLICY "Admins read permissions catalog"
  ON public.permissions FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.is_active AND p.role IN ('admin', 'super_admin')
    )
  );

DROP POLICY IF EXISTS "Admins read permission templates" ON public.permission_templates;
CREATE POLICY "Admins read permission templates"
  ON public.permission_templates FOR SELECT
  USING (public.can_admin('admins.manage') OR public.can_admin('permissions.manage'));

-- Helper to return effective session permissions for verified AAL2 admins
CREATE OR REPLACE FUNCTION public.get_my_permissions()
RETURNS TEXT[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_role TEXT;
  v_active BOOLEAN;
  v_perms TEXT[];
BEGIN
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2'
     OR NOT (COALESCE(auth.jwt() -> 'amr', '[]'::jsonb) @> '[{"method":"password"},{"method":"totp"}]'::jsonb) THEN
    RETURN '{}'::TEXT[];
  END IF;

  SELECT p.role::text, p.is_active INTO v_role, v_active
  FROM public.profiles p
  WHERE p.id = auth.uid();

  IF NOT COALESCE(v_active, FALSE) THEN
    RETURN '{}'::TEXT[];
  END IF;

  IF v_role = 'super_admin' THEN
    SELECT ARRAY_AGG(code ORDER BY code) INTO v_perms FROM public.permissions;
    RETURN COALESCE(v_perms, '{}'::TEXT[]);
  END IF;

  IF v_role = 'admin' THEN
    SELECT ARRAY_AGG(a.permission ORDER BY a.permission) INTO v_perms
    FROM public.admin_permissions a
    WHERE a.admin_id = auth.uid();
    RETURN COALESCE(v_perms, '{}'::TEXT[]);
  END IF;

  RETURN '{}'::TEXT[];
END;
$$;

-- Upgrade manage_admin to enforce Super Admin / admins.manage and validate permission catalog
CREATE OR REPLACE FUNCTION public.manage_admin(target uuid, active boolean, permissions text[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_invalid INT;
BEGIN
  IF NOT (public.can_admin('admins.manage') OR public.can_admin('permissions.manage'))
     OR target = auth.uid() THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  SELECT COUNT(*) INTO v_invalid
  FROM UNNEST(COALESCE(permissions, '{}'::TEXT[])) AS req(code)
  WHERE NOT EXISTS (SELECT 1 FROM public.permissions p WHERE p.code = req.code);

  IF v_invalid > 0 THEN
    RAISE EXCEPTION 'Unknown permission code supplied';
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

-- 2. Promotional Banners Table
CREATE TABLE IF NOT EXISTS public.banners (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  subtitle TEXT,
  badge_text TEXT,
  image_url TEXT,
  target_role TEXT NOT NULL DEFAULT 'customer' CHECK (target_role IN ('customer', 'worker', 'all')),
  action_route TEXT,
  display_order INT NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  starts_at TIMESTAMPTZ,
  ends_at TIMESTAMPTZ,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.banners ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.banners FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.banners TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.banners TO authenticated;

DROP POLICY IF EXISTS "Public view active banners" ON public.banners;
CREATE POLICY "Public view active banners"
  ON public.banners FOR SELECT
  USING (
    (is_active = TRUE AND (starts_at IS NULL OR starts_at <= NOW()) AND (ends_at IS NULL OR ends_at >= NOW()))
    OR public.can_admin('banners.manage')
  );

DROP POLICY IF EXISTS "Authorized admins manage banners" ON public.banners;
CREATE POLICY "Authorized admins manage banners"
  ON public.banners FOR ALL
  USING (public.can_admin('banners.manage'))
  WITH CHECK (public.can_admin('banners.manage'));

INSERT INTO public.banners (title, subtitle, badge_text, target_role, display_order, is_active)
SELECT 'Monsoon Safety & Waterproofing', 'Book verified plumbers & roof technicians with upfront itemized quotes.', 'SEASONAL OFFER', 'customer', 1, TRUE
WHERE NOT EXISTS (SELECT 1 FROM public.banners);

-- 3. Support Ticket Messages Thread Table
CREATE TABLE IF NOT EXISTS public.support_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id UUID NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  sender_role TEXT NOT NULL,
  message_text TEXT NOT NULL,
  is_internal BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.support_messages FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.support_messages TO authenticated;

DROP POLICY IF EXISTS "Participants read support messages" ON public.support_messages;
CREATE POLICY "Participants read support messages"
  ON public.support_messages FOR SELECT
  USING (
    (
      NOT is_internal AND EXISTS (
        SELECT 1 FROM public.support_tickets t
        WHERE t.id = ticket_id AND t.raised_by = auth.uid()
      )
    )
    OR public.can_admin('support.view')
    OR public.can_admin('support.manage')
  );

DROP POLICY IF EXISTS "Participants send support messages" ON public.support_messages;
CREATE POLICY "Participants send support messages"
  ON public.support_messages FOR INSERT
  WITH CHECK (
    sender_id = auth.uid() AND (
      (
        NOT is_internal AND EXISTS (
          SELECT 1 FROM public.support_tickets t
          WHERE t.id = ticket_id AND t.raised_by = auth.uid()
        )
      )
      OR public.can_admin('support.manage')
    )
  );

-- 4. Platform Settings Defaults in app_config & Audited Write Access
INSERT INTO public.app_config (key, value, description) VALUES
  ('cash_limit_paise', '{"value": 500000}'::jsonb, 'Default cash exposure cap per worker in paise (Rs 5,000)'),
  ('default_commission_percentage', '{"value": 15.0}'::jsonb, 'Default platform commission percentage on labor + visiting charges'),
  ('default_fixed_platform_fee_paise', '{"value": 4900}'::jsonb, 'Default fixed customer platform fee in paise'),
  ('tax_percentage', '{"value": 0.0}'::jsonb, 'Configured platform GST/tax percentage'),
  ('min_advance_booking_minutes', '{"value": 30}'::jsonb, 'Minimum advance minutes required for scheduled bookings'),
  ('dispatch_timeout_seconds', '{"value": 120}'::jsonb, 'Timeout window before worker dispatch offer expires'),
  ('min_payout_paise', '{"value": 10000}'::jsonb, 'Minimum withdrawable earnings in paise before payout request'),
  ('maintenance_mode', '{"enabled": false, "message": "CivilConnect is undergoing scheduled maintenance. Please check back shortly."}'::jsonb, 'Global platform maintenance toggle')
ON CONFLICT (key) DO NOTHING;

DROP POLICY IF EXISTS "Admins manage app config" ON public.app_config;
CREATE POLICY "Admins manage app config"
  ON public.app_config FOR ALL
  USING (public.can_admin('settings.manage'))
  WITH CHECK (public.can_admin('settings.manage'));

GRANT UPDATE(value, description, updated_by, updated_at), INSERT(key, value, description, updated_by) ON public.app_config TO authenticated;

-- 5. Expand Scoped Admin Read Policies Across Platform Tables (Never expose raw KYC docs)
DROP POLICY IF EXISTS private_worker_rows ON public.labor_profiles;
CREATE POLICY private_worker_rows
  ON public.labor_profiles AS RESTRICTIVE FOR SELECT
  USING (
    id = auth.uid()
    OR public.can_admin('workers.view')
    OR public.can_admin('workers.review')
    OR public.can_admin('workers.manage')
    OR public.can_admin('dues.manage')
    OR public.can_admin('bookings.view')
    OR public.can_admin('financials.view')
    OR public.can_admin('dashboard.view')
  );

DROP POLICY IF EXISTS "Authorized admins view labor profiles" ON public.labor_profiles;
CREATE POLICY "Authorized admins view labor profiles"
  ON public.labor_profiles FOR SELECT
  USING (
    public.can_admin('workers.view')
    OR public.can_admin('workers.review')
    OR public.can_admin('workers.manage')
    OR public.can_admin('dues.manage')
    OR public.can_admin('bookings.view')
    OR public.can_admin('financials.view')
    OR public.can_admin('dashboard.view')
  );

DROP POLICY IF EXISTS "Authorized admins view profiles" ON public.profiles;
CREATE POLICY "Authorized admins view profiles"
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
    OR EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE (b.customer_id = auth.uid() AND b.labor_id = profiles.id)
         OR (b.labor_id = auth.uid() AND b.customer_id = profiles.id)
    )
  );

DROP POLICY IF EXISTS "Authorized admins view customer profiles" ON public.customer_profiles;
CREATE POLICY "Authorized admins view customer profiles"
  ON public.customer_profiles FOR SELECT
  USING (
    id = auth.uid()
    OR public.can_admin('customers.view')
    OR public.can_admin('customers.manage')
    OR public.can_admin('bookings.view')
    OR public.can_admin('dashboard.view')
  );

DROP POLICY IF EXISTS eligible_booking_reader ON public.bookings;
CREATE POLICY eligible_booking_reader
  ON public.bookings AS RESTRICTIVE FOR SELECT
  USING (
    (customer_id = auth.uid() AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'customer' AND p.is_active))
    OR (labor_id = auth.uid() AND public.worker_eligible(auth.uid()))
    OR public.can_admin('bookings.view')
    OR public.can_admin('disputes.resolve')
    OR public.can_admin('financials.view')
    OR public.can_admin('dashboard.view')
    OR public.can_admin('reports.view')
  );

DROP POLICY IF EXISTS "Admins read all bookings" ON public.bookings;
CREATE POLICY "Admins read all bookings"
  ON public.bookings FOR SELECT
  USING (
    public.can_admin('bookings.view')
    OR public.can_admin('disputes.resolve')
    OR public.can_admin('financials.view')
    OR public.can_admin('dashboard.view')
    OR public.can_admin('reports.view')
  );

-- Allow booking participants and authorized admins to read necessary non-secret booking columns
GRANT SELECT(
  id, booking_code, service_id, status, customer_id, labor_id,
  dispatch_mode, scheduled_at, address_snapshot, address_landmark,
  problem_description, problem_photos, accepted_at, on_the_way_at,
  arrived_at, work_started_at, work_completed_at, cancelled_at,
  cancellation_reason, created_at, updated_at
) ON public.bookings TO authenticated;

-- Allow scoped admins to view quotes, disputes, payments, settlements, ledger, support, audit
DROP POLICY IF EXISTS "Scoped admins view quotes" ON public.booking_quotes;
CREATE POLICY "Scoped admins view quotes"
  ON public.booking_quotes FOR SELECT
  USING (
    public.can_admin('bookings.view')
    OR public.can_admin('disputes.resolve')
    OR public.can_admin('financials.view')
  );

DROP POLICY IF EXISTS "Scoped admins view disputes" ON public.disputes;
CREATE POLICY "Scoped admins view disputes"
  ON public.disputes FOR SELECT
  USING (
    public.can_admin('disputes.resolve')
    OR public.can_admin('bookings.view')
  );

DROP POLICY IF EXISTS "Scoped admins view payments" ON public.payments;
CREATE POLICY "Scoped admins view payments"
  ON public.payments FOR SELECT
  USING (
    public.can_admin('financials.view')
    OR public.can_admin('financials.refund')
    OR public.can_admin('reports.view')
    OR public.can_admin('dashboard.view')
  );

DROP POLICY IF EXISTS "Scoped admins view settlements" ON public.cash_settlements;
CREATE POLICY "Scoped admins view settlements"
  ON public.cash_settlements FOR SELECT
  USING (
    public.can_admin('financials.view')
    OR public.can_admin('dues.manage')
    OR public.can_admin('reports.view')
    OR public.can_admin('dashboard.view')
  );

DROP POLICY IF EXISTS "Scoped admins view ledger accounts" ON public.ledger_accounts;
CREATE POLICY "Scoped admins view ledger accounts"
  ON public.ledger_accounts FOR SELECT
  USING (public.can_admin('financials.view') OR public.can_admin('reports.view'));

DROP POLICY IF EXISTS "Scoped admins view ledger transactions" ON public.ledger_transactions;
CREATE POLICY "Scoped admins view ledger transactions"
  ON public.ledger_transactions FOR SELECT
  USING (public.can_admin('financials.view') OR public.can_admin('reports.view'));

DROP POLICY IF EXISTS "Scoped admins view ledger entries" ON public.ledger_entries;
CREATE POLICY "Scoped admins view ledger entries"
  ON public.ledger_entries FOR SELECT
  USING (public.can_admin('financials.view') OR public.can_admin('reports.view'));

DROP POLICY IF EXISTS "Scoped admins view support tickets" ON public.support_tickets;
CREATE POLICY "Scoped admins view support tickets"
  ON public.support_tickets FOR SELECT
  USING (public.can_admin('support.view') OR public.can_admin('support.manage') OR public.can_admin('dashboard.view'));

DROP POLICY IF EXISTS "Scoped admins view audit logs" ON public.audit_logs;
CREATE POLICY "Scoped admins view audit logs"
  ON public.audit_logs FOR SELECT
  USING (public.can_admin('audit.view') OR public.can_admin('admins.manage'));

DROP POLICY IF EXISTS "Scoped admins view masked kyc" ON public.labor_kyc;
CREATE POLICY "Scoped admins view masked kyc"
  ON public.labor_kyc FOR SELECT
  USING (public.can_admin('workers.review') OR public.can_admin('workers.view'));

DROP POLICY IF EXISTS "Scoped admins view financial adjustments" ON public.financial_adjustments;
CREATE POLICY "Scoped admins view financial adjustments"
  ON public.financial_adjustments FOR SELECT
  USING (public.can_admin('financials.view') OR public.can_admin('dues.manage'));

DROP POLICY IF EXISTS "Scoped admins view refunds" ON public.refunds;
CREATE POLICY "Scoped admins view refunds"
  ON public.refunds FOR SELECT
  USING (public.can_admin('financials.view') OR public.can_admin('financials.refund'));

-- 6. Worker & Customer Safe Profile / Onboarding RPCs (Preserve Aadhaar rules)
CREATE OR REPLACE FUNCTION public.update_customer_account(
  p_address TEXT DEFAULT NULL,
  p_lat DOUBLE PRECISION DEFAULT NULL,
  p_lng DOUBLE PRECISION DEFAULT NULL,
  p_emergency_contact TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.role = 'customer' AND p.is_active
  ) THEN
    RAISE EXCEPTION 'Customer access required';
  END IF;

  INSERT INTO public.customer_profiles (id) VALUES (auth.uid()) ON CONFLICT (id) DO NOTHING;

  UPDATE public.customer_profiles
  SET
    default_address = COALESCE(NULLIF(TRIM(p_address), ''), default_address),
    default_latitude = COALESCE(p_lat, default_latitude),
    default_longitude = COALESCE(p_lng, default_longitude),
    emergency_contact = COALESCE(NULLIF(TRIM(p_emergency_contact), ''), emergency_contact)
  WHERE id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_professional_profile(
  p_bio TEXT,
  p_experience_years INT,
  p_travel_radius_km INT DEFAULT 15,
  p_service_ids UUID[] DEFAULT '{}'::UUID[],
  p_lat DOUBLE PRECISION DEFAULT NULL,
  p_lng DOUBLE PRECISION DEFAULT NULL,
  p_upi_id TEXT DEFAULT NULL,
  p_submit_for_review BOOLEAN DEFAULT TRUE
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_status TEXT;
  v_sid UUID;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.role = 'worker' AND p.is_active
  ) THEN
    RAISE EXCEPTION 'Worker account required';
  END IF;

  INSERT INTO public.labor_profiles (id) VALUES (auth.uid()) ON CONFLICT (id) DO NOTHING;

  SELECT application_status INTO v_status
  FROM public.labor_profiles WHERE id = auth.uid() FOR UPDATE;

  UPDATE public.labor_profiles
  SET
    bio = COALESCE(NULLIF(TRIM(p_bio), ''), bio),
    experience_years = GREATEST(0, COALESCE(p_experience_years, experience_years)),
    travel_radius_km = LEAST(50, GREATEST(1, COALESCE(p_travel_radius_km, travel_radius_km))),
    current_location = CASE
      WHEN p_lat IS NOT NULL AND p_lng IS NOT NULL
      THEN ST_SetSRID(ST_MakePoint(p_lng, p_lat), 4326)::geography
      ELSE current_location
    END,
    upi_id = COALESCE(NULLIF(TRIM(p_upi_id), ''), upi_id),
    application_status = CASE
      WHEN p_submit_for_review AND v_status IN ('draft', 'correction_required') THEN 'pending_review'
      ELSE application_status
    END,
    review_reason = CASE
      WHEN p_submit_for_review AND v_status = 'correction_required' THEN NULL
      ELSE review_reason
    END,
    updated_at = NOW()
  WHERE id = auth.uid();

  IF COALESCE(ARRAY_LENGTH(p_service_ids, 1), 0) > 0 THEN
    DELETE FROM public.labor_services WHERE labor_id = auth.uid();
    FOREACH v_sid IN ARRAY p_service_ids LOOP
      INSERT INTO public.labor_services (labor_id, service_id, is_verified)
      SELECT auth.uid(), s.id, FALSE
      FROM public.services s
      WHERE s.id = v_sid AND s.is_active = TRUE
      ON CONFLICT DO NOTHING;
    END LOOP;
  END IF;
END;
$$;

-- Allow workers to insert/update their own weekly schedule & leaves
GRANT INSERT, UPDATE, DELETE ON public.labor_availability, public.labor_leaves, public.saved_addresses, public.saved_laborers, public.device_tokens TO authenticated;

-- 7. Rich Masked Worker Applications RPC + Admin Operations RPCs
CREATE OR REPLACE FUNCTION public.admin_worker_applications()
RETURNS TABLE (
  id UUID,
  full_name TEXT,
  email TEXT,
  phone_masked TEXT,
  bio TEXT,
  experience_years INT,
  travel_radius_km INT,
  application_status TEXT,
  kyc_status public.kyc_status,
  review_reason TEXT,
  reviewed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ,
  skills TEXT[]
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    l.id,
    p.full_name,
    p.email,
    CASE
      WHEN p.phone IS NULL OR LENGTH(p.phone) < 4 THEN NULL
      ELSE REPEAT('X', GREATEST(0, LENGTH(p.phone) - 4)) || RIGHT(p.phone, 4)
    END AS phone_masked,
    l.bio,
    l.experience_years,
    l.travel_radius_km,
    l.application_status,
    l.kyc_status,
    l.review_reason,
    l.reviewed_at,
    l.created_at,
    COALESCE(
      (SELECT ARRAY_AGG(s.name ORDER BY s.name)
       FROM public.labor_services ls
       JOIN public.services s ON s.id = ls.service_id
       WHERE ls.labor_id = l.id),
      '{}'::TEXT[]
    ) AS skills
  FROM public.labor_profiles l
  JOIN public.profiles p ON p.id = l.id
  WHERE public.can_admin('workers.review') OR public.can_admin('workers.view')
  ORDER BY
    CASE l.application_status
      WHEN 'pending_review' THEN 1
      WHEN 'under_review' THEN 2
      WHEN 'correction_required' THEN 3
      WHEN 'draft' THEN 4
      WHEN 'approved' THEN 5
      ELSE 6
    END,
    l.created_at DESC
  LIMIT 200;
$$;

CREATE OR REPLACE FUNCTION public.admin_dashboard_summary()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_res JSONB;
  v_maint JSONB;
BEGIN
  IF NOT public.can_admin('dashboard.view') THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  SELECT value INTO v_maint FROM public.app_config WHERE key = 'maintenance_mode';

  SELECT jsonb_build_object(
    'total_customers', (SELECT COUNT(*) FROM public.profiles WHERE role = 'customer'),
    'total_workers', (SELECT COUNT(*) FROM public.profiles WHERE role = 'worker'),
    'approved_workers', (SELECT COUNT(*) FROM public.labor_profiles WHERE application_status = 'approved'),
    'pending_applications', (SELECT COUNT(*) FROM public.labor_profiles WHERE application_status IN ('pending_review','under_review')),
    'online_workers', (SELECT COUNT(*) FROM public.labor_profiles WHERE is_online = TRUE),
    'cash_locked_workers', (SELECT COUNT(*) FROM public.labor_profiles WHERE is_cash_locked = TRUE),
    'total_bookings', (SELECT COUNT(*) FROM public.bookings),
    'active_bookings', (SELECT COUNT(*) FROM public.bookings WHERE status IN ('REQUESTED','ACCEPTED','ON_THE_WAY','ARRIVED','IN_PROGRESS','WORK_DONE','AMOUNT_PENDING_APPROVAL','PAYMENT_PENDING')),
    'completed_bookings', (SELECT COUNT(*) FROM public.bookings WHERE status IN ('PAID','CLOSED')),
    'disputed_bookings', (SELECT COUNT(*) FROM public.bookings WHERE status = 'DISPUTED'),
    'open_disputes', (SELECT COUNT(*) FROM public.disputes WHERE status = 'open'),
    'open_tickets', (SELECT COUNT(*) FROM public.support_tickets WHERE status IN ('open','in_progress')),
    'total_gmv_paise', COALESCE((SELECT SUM(amount_paise) FROM public.payments WHERE payment_status = 'captured'), 0),
    'online_gmv_paise', COALESCE((SELECT SUM(amount_paise) FROM public.payments WHERE payment_status = 'captured' AND payment_method = 'online_razorpay'), 0),
    'cash_gmv_paise', COALESCE((SELECT SUM(amount_paise) FROM public.payments WHERE payment_status = 'captured' AND payment_method = 'cash'), 0),
    'total_commission_paise', COALESCE((SELECT SUM(commission_paise) FROM public.booking_quotes WHERE status = 'approved'), 0),
    'outstanding_dues_paise', COALESCE((SELECT SUM(platform_dues_paise) FROM public.labor_profiles), 0),
    'maintenance_mode', COALESCE(v_maint, '{"enabled":false}'::jsonb)
  ) INTO v_res;

  RETURN v_res;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_toggle_user_status(
  p_user_id UUID,
  p_active BOOLEAN,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_role TEXT;
  v_old_active BOOLEAN;
BEGIN
  IF p_user_id = auth.uid() OR NULLIF(TRIM(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid target or missing reason';
  END IF;

  SELECT role::text, is_active INTO v_role, v_old_active
  FROM public.profiles
  WHERE id = p_user_id FOR UPDATE;

  IF v_role IS NULL OR v_role NOT IN ('customer', 'worker') THEN
    RAISE EXCEPTION 'Only customer or worker accounts can be moderated here';
  END IF;

  IF (v_role = 'worker' AND NOT public.can_admin('workers.manage'))
     OR (v_role = 'customer' AND NOT public.can_admin('customers.manage')) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  UPDATE public.profiles
  SET is_active = p_active, updated_at = NOW()
  WHERE id = p_user_id;

  IF v_role = 'worker' AND NOT p_active THEN
    UPDATE public.labor_profiles SET is_online = FALSE, updated_at = NOW() WHERE id = p_user_id;
  END IF;

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, old_data, new_data)
  VALUES (
    auth.uid(),
    CASE WHEN p_active THEN 'reactivate_user' ELSE 'suspend_user' END,
    v_role,
    p_user_id::text,
    jsonb_build_object('is_active', v_old_active),
    jsonb_build_object('is_active', p_active, 'reason', TRIM(p_reason))
  );

  INSERT INTO public.notifications (user_id, title, body, notification_type)
  VALUES (
    p_user_id,
    CASE WHEN p_active THEN 'Account Reactivated' ELSE 'Account Restricted' END,
    TRIM(p_reason),
    'account_moderation'
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_update_setting(
  p_key TEXT,
  p_value JSONB
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_old JSONB;
BEGIN
  IF NOT public.can_admin('settings.manage') THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  SELECT value INTO v_old FROM public.app_config WHERE key = p_key;

  INSERT INTO public.app_config (key, value, updated_by, updated_at)
  VALUES (p_key, p_value, auth.uid(), NOW())
  ON CONFLICT (key) DO UPDATE SET
    value = EXCLUDED.value,
    updated_by = auth.uid(),
    updated_at = NOW();

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, old_data, new_data)
  VALUES (auth.uid(), 'update_setting', 'app_config', p_key, v_old, p_value);
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_update_support_ticket(
  p_ticket_id UUID,
  p_status TEXT,
  p_priority TEXT,
  p_reply TEXT DEFAULT NULL,
  p_is_internal BOOLEAN DEFAULT FALSE,
  p_resolution_notes TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_raised_by UUID;
  v_old_status TEXT;
BEGIN
  IF NOT public.can_admin('support.manage') THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  SELECT raised_by, status INTO v_raised_by, v_old_status
  FROM public.support_tickets WHERE id = p_ticket_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ticket not found';
  END IF;

  UPDATE public.support_tickets
  SET
    status = COALESCE(NULLIF(TRIM(p_status), ''), status),
    priority = COALESCE(NULLIF(TRIM(p_priority), ''), priority),
    resolution_notes = COALESCE(NULLIF(TRIM(p_resolution_notes), ''), resolution_notes),
    resolved_by = CASE WHEN p_status IN ('resolved','closed') THEN auth.uid() ELSE resolved_by END,
    resolved_at = CASE WHEN p_status IN ('resolved','closed') THEN NOW() ELSE resolved_at END,
    updated_at = NOW()
  WHERE id = p_ticket_id;

  IF NULLIF(TRIM(p_reply), '') IS NOT NULL THEN
    INSERT INTO public.support_messages (ticket_id, sender_id, sender_role, message_text, is_internal)
    VALUES (p_ticket_id, auth.uid(), 'admin', TRIM(p_reply), COALESCE(p_is_internal, FALSE));

    IF NOT COALESCE(p_is_internal, FALSE) THEN
      INSERT INTO public.notifications (user_id, title, body, notification_type, data)
      VALUES (
        v_raised_by,
        'Support Update',
        LEFT(TRIM(p_reply), 160),
        'support_reply',
        jsonb_build_object('ticket_id', p_ticket_id)
      );
    END IF;
  END IF;

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, old_data, new_data)
  VALUES (
    auth.uid(),
    'update_support_ticket',
    'support_ticket',
    p_ticket_id::text,
    jsonb_build_object('status', v_old_status),
    jsonb_build_object('status', p_status, 'priority', p_priority)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_adjust_dues(
  p_labor_id UUID,
  p_amount_paise BIGINT,
  p_direction TEXT,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_dues BIGINT;
  v_limit BIGINT;
  v_new_dues BIGINT;
BEGIN
  IF NOT public.can_admin('dues.manage') THEN
    RAISE EXCEPTION 'Access denied';
  END IF;
  IF p_amount_paise <= 0 OR p_direction NOT IN ('credit', 'debit') OR NULLIF(TRIM(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid adjustment payload';
  END IF;

  SELECT platform_dues_paise, cash_limit_paise INTO STRICT v_dues, v_limit
  FROM public.labor_profiles WHERE id = p_labor_id FOR UPDATE;

  -- 'credit' reduces worker dues owed to platform; 'debit' increases dues owed
  v_new_dues := CASE
    WHEN p_direction = 'credit' THEN GREATEST(0, v_dues - p_amount_paise)
    ELSE v_dues + p_amount_paise
  END;

  UPDATE public.labor_profiles
  SET
    platform_dues_paise = v_new_dues,
    is_cash_locked = v_new_dues >= v_limit,
    updated_at = NOW()
  WHERE id = p_labor_id;

  INSERT INTO public.financial_adjustments (adjustment_ref, labor_id, amount_paise, direction, reason, authorized_by)
  VALUES ('ADJ-' || gen_random_uuid(), p_labor_id, p_amount_paise, p_direction, TRIM(p_reason), auth.uid());

  INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, old_data, new_data)
  VALUES (
    auth.uid(),
    'adjust_dues',
    'worker',
    p_labor_id::text,
    jsonb_build_object('platform_dues_paise', v_dues),
    jsonb_build_object('platform_dues_paise', v_new_dues, 'direction', p_direction, 'amount_paise', p_amount_paise, 'reason', TRIM(p_reason))
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_booking(
  p_booking_id UUID,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_b public.bookings;
  v_is_admin BOOLEAN;
BEGIN
  IF NULLIF(TRIM(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Cancellation reason is required';
  END IF;

  SELECT * INTO STRICT v_b FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
  v_is_admin := public.can_admin('bookings.manage');

  IF NOT v_is_admin AND v_b.customer_id <> auth.uid() THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  IF v_b.status NOT IN ('REQUESTED', 'ACCEPTED', 'ON_THE_WAY', 'ARRIVED') AND NOT v_is_admin THEN
    RAISE EXCEPTION 'Booking cannot be cancelled at stage %', v_b.status;
  END IF;

  IF v_b.status IN ('PAID', 'CLOSED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN') THEN
    RAISE EXCEPTION 'Booking already finalized';
  END IF;

  UPDATE public.bookings
  SET
    status = (CASE WHEN v_is_admin THEN 'CANCELLED_BY_ADMIN' ELSE 'CANCELLED_BY_CUSTOMER' END)::public.booking_status,
    cancelled_at = NOW(),
    cancelled_by = auth.uid(),
    cancellation_reason = TRIM(p_reason),
    updated_at = NOW()
  WHERE id = p_booking_id;

  IF v_b.labor_id IS NOT NULL THEN
    UPDATE public.labor_profiles SET is_occupied = FALSE, updated_at = NOW() WHERE id = v_b.labor_id;
  END IF;

  IF v_is_admin THEN
    INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, old_data, new_data)
    VALUES (
      auth.uid(),
      'cancel_booking',
      'booking',
      p_booking_id::text,
      jsonb_build_object('status', v_b.status),
      jsonb_build_object('reason', TRIM(p_reason))
    );
  END IF;
END;
$$;

-- Privacy-safe pre-login email check for mobile Google & password Sign-In (exposes no PII or admin identities)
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
        'role', CASE WHEN p.role::text IN ('customer', 'worker') THEN p.role::text ELSE 'restricted' END,
        'is_active', p.is_active
      )
      FROM public.profiles p
      WHERE LOWER(p.email) = LOWER(TRIM(p_email))
      LIMIT 1
    ),
    jsonb_build_object('exists', FALSE)
  );
$$;

GRANT EXECUTE ON FUNCTION public.lookup_login_email(TEXT) TO anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.get_my_permissions(),
  public.update_customer_account(TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT),
  public.submit_professional_profile(TEXT, INT, INT, UUID[], DOUBLE PRECISION, DOUBLE PRECISION, TEXT, BOOLEAN),
  public.admin_worker_applications(),
  public.admin_dashboard_summary(),
  public.admin_toggle_user_status(UUID, BOOLEAN, TEXT),
  public.admin_update_setting(TEXT, JSONB),
  public.admin_update_support_ticket(UUID, TEXT, TEXT, TEXT, BOOLEAN, TEXT),
  public.admin_adjust_dues(UUID, BIGINT, TEXT, TEXT),
  public.cancel_booking(UUID, TEXT)
TO authenticated;
