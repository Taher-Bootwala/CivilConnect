-- CivilConnect Migration 202612120001:
-- Super Admin first-login device passkey requirement tracking (per-account, opt-in/default for new accounts).

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS require_passkey_setup BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS passkey_enrolled_at TIMESTAMPTZ;

-- Keep passkey enforcement columns strictly backend-managed (never writable via client PostgREST PATCH).
REVOKE UPDATE (require_passkey_setup, passkey_enrolled_at)
  ON public.profiles
  FROM PUBLIC, anon, authenticated;

CREATE INDEX IF NOT EXISTS idx_profiles_super_admin_role
  ON public.profiles (role, is_active)
  WHERE role = 'super_admin';
