-- ============================================================================
-- CivilConnect Hotfix Migration 202612090001:
-- 1. Fixes 42P17 ("infinite recursion detected in policy for relation profiles")
--    caused by mutual RLS checks between public.profiles and public.bookings.
-- 2. Fixes HTTP 500 ("Database error saving new user") in handle_new_user()
--    during email/Google/phone signup by making phone nullable, aligning
--    user_role enum values, extracting metadata phone/name safely, and using
--    idempotent upserts.
-- Run this script once in the Supabase SQL Editor.
-- ============================================================================

-- 1. Ensure user_role enum has 'worker' and 'super_admin'
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_enum e
    JOIN pg_catalog.pg_type t ON e.enumtypid = t.oid
    JOIN pg_catalog.pg_namespace n ON n.oid = t.typnamespace
    WHERE n.nspname = 'public' AND t.typname = 'user_role' AND e.enumlabel = 'professional'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_enum e
    JOIN pg_catalog.pg_type t ON e.enumtypid = t.oid
    JOIN pg_catalog.pg_namespace n ON n.oid = t.typnamespace
    WHERE n.nspname = 'public' AND t.typname = 'user_role' AND e.enumlabel = 'worker'
  ) THEN
    ALTER TYPE public.user_role RENAME VALUE 'professional' TO 'worker';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_enum e
    JOIN pg_catalog.pg_type t ON e.enumtypid = t.oid
    JOIN pg_catalog.pg_namespace n ON n.oid = t.typnamespace
    WHERE n.nspname = 'public' AND t.typname = 'user_role' AND e.enumlabel = 'super_admin'
  ) THEN
    ALTER TYPE public.user_role ADD VALUE 'super_admin';
  END IF;
END $$;

-- 2. Ensure public.profiles columns allow email/Google signups before phone OTP
ALTER TABLE public.profiles
  ALTER COLUMN phone DROP NOT NULL;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS first_name TEXT,
  ADD COLUMN IF NOT EXISTS last_name TEXT,
  ADD COLUMN IF NOT EXISTS gender TEXT,
  ADD COLUMN IF NOT EXISTS dob DATE,
  ADD COLUMN IF NOT EXISTS age INT;

-- 3. Non-recursive SECURITY DEFINER helpers for RLS policies
CREATE OR REPLACE FUNCTION public.is_booking_counterparty(p_profile_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.bookings b
    WHERE (b.customer_id = auth.uid() AND b.labor_id = p_profile_id)
       OR (b.labor_id = auth.uid() AND b.customer_id = p_profile_id)
  );
$$;

CREATE OR REPLACE FUNCTION public.is_active_customer(p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_user_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = p_user_id AND p.role::text = 'customer' AND p.is_active
  );
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.can_admin('super.only');
$$;

REVOKE ALL ON FUNCTION public.is_booking_counterparty(UUID), public.is_active_customer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_booking_counterparty(UUID), public.is_active_customer(UUID) TO authenticated;

-- 4. Fix mutual RLS recursion between public.profiles and public.bookings
DROP POLICY IF EXISTS "Users can view all active profiles" ON public.profiles;
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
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
    OR public.is_booking_counterparty(profiles.id)
  );

DROP POLICY IF EXISTS eligible_booking_reader ON public.bookings;
CREATE POLICY eligible_booking_reader
  ON public.bookings AS RESTRICTIVE FOR SELECT
  USING (
    (customer_id = auth.uid() AND public.is_active_customer(auth.uid()))
    OR (labor_id = auth.uid() AND public.worker_eligible(auth.uid()))
    OR public.can_admin('bookings.view')
    OR public.can_admin('disputes.resolve')
    OR public.can_admin('financials.view')
    OR public.can_admin('dashboard.view')
    OR public.can_admin('reports.view')
  );

-- 5. Fix handle_new_user() trigger so signUp never fails with 500
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  requested TEXT := COALESCE(NULLIF(TRIM(NEW.raw_user_meta_data->>'role'), ''), 'customer');
  v_role_text TEXT;
  v_full_name TEXT;
  v_first_name TEXT;
  v_last_name TEXT;
  v_email TEXT;
  v_phone TEXT;
  v_avatar TEXT;
BEGIN
  IF requested NOT IN ('customer', 'worker', 'professional') THEN
    RAISE EXCEPTION 'Invalid account type';
  END IF;

  IF requested IN ('worker', 'professional') THEN
    IF EXISTS (
      SELECT 1
      FROM pg_catalog.pg_enum e
      JOIN pg_catalog.pg_type t ON e.enumtypid = t.oid
      JOIN pg_catalog.pg_namespace n ON n.oid = t.typnamespace
      WHERE n.nspname = 'public' AND t.typname = 'user_role' AND e.enumlabel = 'worker'
    ) THEN
      v_role_text := 'worker';
    ELSE
      v_role_text := 'professional';
    END IF;
  ELSE
    v_role_text := 'customer';
  END IF;

  v_full_name := COALESCE(
    NULLIF(TRIM(NEW.raw_user_meta_data->>'full_name'), ''),
    NULLIF(TRIM(NEW.raw_user_meta_data->>'name'), ''),
    COALESCE(NULLIF(TRIM(SPLIT_PART(COALESCE(NEW.email, ''), '@', 1)), ''), 'CivilConnect User')
  );

  v_first_name := COALESCE(
    NULLIF(TRIM(NEW.raw_user_meta_data->>'given_name'), ''),
    NULLIF(TRIM(SPLIT_PART(v_full_name, ' ', 1)), ''),
    ''
  );

  v_last_name := COALESCE(
    NULLIF(TRIM(NEW.raw_user_meta_data->>'family_name'), ''),
    CASE
      WHEN POSITION(' ' IN v_full_name) > 0
      THEN TRIM(SUBSTRING(v_full_name FROM POSITION(' ' IN v_full_name) + 1))
      ELSE ''
    END
  );

  v_email := NULLIF(TRIM(COALESCE(NEW.email, '')), '');
  v_phone := COALESCE(
    NULLIF(TRIM(COALESCE(NEW.phone, '')), ''),
    NULLIF(TRIM(COALESCE(NEW.raw_user_meta_data->>'phone', '')), '')
  );
  v_avatar := COALESCE(
    NULLIF(TRIM(COALESCE(NEW.raw_user_meta_data->>'avatar_url', '')), ''),
    NULLIF(TRIM(COALESCE(NEW.raw_user_meta_data->>'picture', '')), '')
  );

  INSERT INTO public.profiles (
    id, role, full_name, first_name, last_name, email, phone, avatar_url, is_active, created_at, updated_at
  )
  VALUES (
    NEW.id,
    v_role_text::public.user_role,
    v_full_name,
    v_first_name,
    v_last_name,
    v_email,
    v_phone,
    v_avatar,
    TRUE,
    NOW(),
    NOW()
  )
  ON CONFLICT (id) DO UPDATE SET
    email = COALESCE(EXCLUDED.email, public.profiles.email),
    phone = COALESCE(EXCLUDED.phone, public.profiles.phone),
    full_name = CASE
      WHEN COALESCE(TRIM(public.profiles.full_name), '') = '' THEN EXCLUDED.full_name
      ELSE public.profiles.full_name
    END,
    first_name = COALESCE(NULLIF(public.profiles.first_name, ''), EXCLUDED.first_name),
    last_name = COALESCE(NULLIF(public.profiles.last_name, ''), EXCLUDED.last_name),
    avatar_url = COALESCE(public.profiles.avatar_url, EXCLUDED.avatar_url),
    updated_at = NOW();

  IF v_role_text = 'customer' THEN
    INSERT INTO public.customer_profiles (id) VALUES (NEW.id) ON CONFLICT (id) DO NOTHING;
  ELSE
    INSERT INTO public.labor_profiles (id) VALUES (NEW.id) ON CONFLICT (id) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
