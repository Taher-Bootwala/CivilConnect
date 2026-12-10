# CivilConnect Credential & Secret Rotation Procedure

## Scope & Git History Notice
Because CivilConnect has historically been hosted in a Git repository (`https://github.com/Taher-Bootwala/CivilConnect`), **never rely solely on removing a value from `HEAD`**. Treat any real secret that ever existed in local builds, `.env` files, or earlier commits/documentation as exposed until rotated cleanly by the infrastructure owner.

## Inventory & Rotation Order

| Priority | Provider / Secret Name | Purpose | Rotation Steps |
| :--- | :--- | :--- | :--- |
| **1 (Critical)** | `SUPABASE_SERVICE_ROLE_KEY` & PostgreSQL DB Password | Bypasses RLS in Edge Functions; DB owner access | Rotate JWT secret / service role key and database password in Supabase Dashboard -> Project Settings -> API / Database -> update Edge Function secrets & CI secrets immediately. Note: Rotating Supabase JWT secret invalidates all active mobile/web sessions cleanly. |
| **2 (Critical)** | `RAZORPAY_KEY_SECRET` & `RAZORPAY_WEBHOOK_SECRET` | Razorpay Orders, Payment Links, Refunds, Webhook HMAC | Generate new API Key Secret and separate Webhook Secret in Razorpay Dashboard -> Settings -> API Keys & Webhooks -> update Supabase secrets via `supabase secrets set RAZORPAY_KEY_SECRET=... RAZORPAY_WEBHOOK_SECRET=...` -> revoke old key after transition window. |
| **3 (High)** | `MSG91_AUTH_KEY` & `MSG91_OTP_TEMPLATE_ID` | WhatsApp OTP delivery & verification | Regenerate Authkey in MSG91 Dashboard -> update `MSG91_AUTH_KEY` via `supabase secrets set` -> monitor `rate_limit_buckets` and MSG91 billing logs for unauthorized usage -> revoke prior key. |
| **4 (High)** | `FCM_SERVER_KEY` / Firebase Service Account | Push notifications in `notification-dispatcher` | Rotate / migrate from legacy Server Key to HTTP v1 Service Account JSON in Firebase Console -> store only in Supabase secrets -> revoke old server key. |
| **5 (High)** | `BREVO_API_KEY` / `RESEND_API_KEY` | Worker approval transactional email dispatch | Revoke old API key in Brevo / Resend Dashboard -> create scoped key -> set in Supabase Edge Function secrets. |
| **6 (Medium)** | Android Release Keystore (`*.jks` / `key.properties`) & Google OAuth Client Secret | APK/AAB Play Signing & Supabase Google Auth Provider | Keep Play App Signing keystore exclusively offline/CI vault (`android/key.properties` is `.gitignore`d). Rotate Google OAuth Client Secret in Google Cloud Console -> update Supabase Auth Providers -> Google. |

## Verification After Rotation
1. Confirm `supabase secrets list` shows updated digests with zero secrets committed to Git.
2. Verify `payment-handler` webhook verification rejects requests signed with the retired webhook secret and accepts events signed with the new secret.
3. Verify `msg91-otp`, `admin-operations`, `invite-admin`, and `send-worker-approval-email` succeed in staging.
