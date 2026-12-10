# CivilConnect Security Deployment Checklist

Use this checklist prior to every staging or production promotion. Do not enable public traffic until all release-blocking gates below are verified.

## 1. Credential Hygiene & Secret Rotation
- [ ] Confirm all previously exposed placeholder/historic credentials or distributed build keys (`MSG91_AUTH_KEY`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `SUPABASE_SERVICE_ROLE_KEY`, `FCM_SERVER_KEY`, `BREVO_API_KEY`, `RESEND_API_KEY`) have been rotated per [CREDENTIAL_ROTATION.md](CREDENTIAL_ROTATION.md).
- [ ] Confirm `.env`, `prod.json`, `staging.json`, `*.jks`, `*.keystore`, and `key.properties` are never committed to Git.
- [ ] Configure `ALLOWED_ORIGINS` and `ADMIN_REDIRECT_URL` in Supabase Edge Function secrets (no wildcard `*` CORS).
- [ ] Pass `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_UPLOAD_PRESET` via `--dart-define-from-file` at build time rather than committing secrets.

## 2. Database & Storage Hardening
- [ ] Apply all migrations sequentially up through `supabase/migrations/202612110002_immutable_statement_triggers.sql`.
- [ ] Execute `psql "$STAGING_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/authorization.sql` and confirm transaction rollback test suite exits `0`.
- [ ] Verify Supabase Storage buckets (`kyc-documents` private, `booking-media` private, `public-assets` public without SVG/HTML MIME types) and inspect active policies on `storage.objects`.
- [ ] Provision initial Super Admin strictly via `supabase/scripts/bootstrap_super_admin.sql` inside an authorized DB session and maintain at least two independent Super Admin accounts.

## 3. Edge Functions & Payment Security
- [ ] Deploy all 12 Edge Functions (`supabase functions deploy ...`) with JWT verification enabled for authenticated endpoints; confirm `payment-handler` accepts external webhooks authenticated strictly via `RAZORPAY_WEBHOOK_SECRET` and internal dispatchers (`notification-dispatcher`, `send-worker-approval-email`) reject non-service-role callers.
- [ ] Configure Razorpay Dashboard webhook secret separately from `RAZORPAY_KEY_SECRET` pointing to `payment-handler`, subscribing to `payment.captured`, `order.paid`, and `payment_link.paid`.
- [ ] Test idempotent capture and refund ceilings in Razorpay Test Mode before live cutover.

## 4. Administration Web Hosting (`apps/admin_web`)
- [ ] Verify `admin-dashboard/` (legacy Next.js prototype) is NOT built or deployed anywhere in production.
- [ ] Build admin web exclusively with `flutter build web --target apps/admin_web/main.dart --output build/admin-web`.
- [ ] Deploy behind `apps/admin_web/hosting.conf.template` TLS 1.2/1.3 reverse proxy and verify response headers on `/`, `/index.html`, and `/flutter_bootstrap.js`:
  - `Strict-Transport-Security`
  - `X-Frame-Options: DENY`
  - `X-Content-Type-Options: nosniff`
  - `Referrer-Policy: no-referrer`
  - `Permissions-Policy`
  - `Content-Security-Policy` containing `frame-ancestors 'none'` and `object-src 'none'`
- [ ] Enable Supabase Auth Email+Password + TOTP MFA and short JWT/refresh rotation matching 15-minute admin inactivity timeout.

## 5. Mobile Release (`android/` & `lib/`)
- [ ] Configure `android/key.properties` and dedicated upload/release keystore before Play Store build (do not ship debug-signed release builds).
- [ ] Confirm `AndroidManifest.xml` preserves `android:allowBackup="false"` and `android:usesCleartextTraffic="false"`.
- [ ] Confirm `io.supabase.civilhand://login-callback` matches Supabase Auth Redirect Allowlist and Google OAuth Console client config.
