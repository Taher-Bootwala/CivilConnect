-- Trusted Super Admin Provisioning Script
-- Run inside a transaction via database owner / privileged psql session ONLY.
-- NEVER embed passwords or run from a public mobile or web signup endpoint.
-- Usage:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v operator_id='00000000-0000-4000-8000-000000000000' -f supabase/scripts/bootstrap_super_admin.sql

BEGIN;

DO $$
DECLARE
  v_op UUID := :'operator_id'::uuid;
  v_role TEXT;
BEGIN
  SELECT role::text INTO v_role FROM public.profiles WHERE id = v_op FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Operator profile % not found. Create the verified Supabase Auth identity first.', v_op;
  END IF;
  IF v_role NOT IN ('customer', 'admin', 'super_admin') THEN
    RAISE EXCEPTION 'Operator % has incompatible role %.', v_op, v_role;
  END IF;
END $$;

UPDATE public.profiles
SET role = 'super_admin', is_active = TRUE, updated_at = NOW()
WHERE id = :'operator_id'::uuid;

DELETE FROM public.customer_profiles
WHERE id = :'operator_id'::uuid
  AND EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = :'operator_id'::uuid AND role = 'super_admin'
  );

INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, new_data)
SELECT
  id,
  'bootstrap',
  'administrator',
  id::text,
  jsonb_build_object('role', 'super_admin', 'provisioned_at', NOW())
FROM public.profiles
WHERE id = :'operator_id'::uuid AND role = 'super_admin';

COMMIT;
