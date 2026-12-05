# Administrative Setup & Super Admin Provisioning

## 1. Prerequisites
- Enable Email + Password sign-in and TOTP MFA in Supabase Auth.
- Configure SMTP and add your deployed HTTPS administration origin (e.g. `https://admin.example.com`) to the Supabase Auth redirect allowlist.
- Set `ADMIN_REDIRECT_URL` in Supabase Edge Function secrets.

## 2. Initial Super Admin Provisioning (Zero Public Signup / Zero Hardcoded Credentials)
1. Create the dedicated operator user in Supabase Auth Dashboard or via a trusted server Admin API script with verified email and strong initial password (outside the mobile app).
2. Run `supabase/scripts/bootstrap_super_admin.sql` inside a privileged PostgreSQL transaction, passing the operator's UUID:
   ```sh
   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v operator_id="<OPERATOR_UUID>" -f supabase/scripts/bootstrap_super_admin.sql
   ```
3. The script atomically promotes `profiles.role` to `'super_admin'`, removes any placeholder `customer_profiles` row, and logs a `bootstrap` event to `audit_logs`.
4. Sign in on the Administration Web Console, enroll the displayed TOTP secret in an authenticator app, and verify the 6-digit code to reach `aal2`.

## 3. Inviting & Managing Administrators
- Open **Administrators** inside the Super Admin console and invite an unused work email via `invite-admin` (single-use, expires in 24 hours).
- The invited user opens the link on the Admin Web URL, sets their password (`accept_admin_invitation`), signs in, and enrolls TOTP MFA.
- Assign quick role templates (`Operations Reviewer`, `Customer Support Lead`, `Finance & Settlement Officer`, `Catalogue Manager`) or individual permissions, suspend accounts, or revoke pending invitations at any time via `manage_admin` and `revoke_admin_invitation`.

## 4. MFA Factor Recovery
1. Verify administrator identity out of band.
2. Suspend the administrator immediately from **Administrators** (`is_active = false`).
3. Delete/reset the lost TOTP factor through Supabase Auth Admin API / Dashboard and invalidate active sessions.
4. Reactivate the account so the user enrolls a fresh authenticator factor upon next login. Always maintain at least two verified Super Admins.
