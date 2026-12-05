# CivilConnect staging deployment

Use separate local, staging and production environments. From the repository root supply SUPABASE_URL and SUPABASE_ANON_KEY in an environment-specific Flutter JSON file containing only public client configuration.

```sh
flutter pub get
flutter run --dart-define-from-file=staging.json
flutter build appbundle --dart-define-from-file=staging.json
flutter run -d chrome --target apps/admin_web/main.dart --dart-define-from-file=staging.json
flutter build web --target apps/admin_web/main.dart --output build/admin-web --dart-define-from-file=staging.json
```

Host build/admin-web on the configured administration subdomain with HTTPS, SPA fallback to index.html, no-store caching for HTML and bootstrap, X-Content-Type-Options nosniff, Referrer-Policy no-referrer and frame-ancestors none. Configure SMTP, TOTP and the administrative callback allowlist. The mobile OAuth redirect is io.supabase.civilhand://login-callback. No iOS runner is checked in.

Follow docs/DATABASE_MIGRATIONS.md and docs/ADMIN_SETUP.md. Deploy matching functions only after staging migration checks. Configure the payment endpoint to accept signed Razorpay webhooks without a gateway JWT and retain its application-level authentication for client actions. Restrict dispatchers to backend service callers. Keep service role, MSG91, payment gateway, webhook and mail credentials exclusively in backend secrets. The prior Next.js demonstration is outside the deployment target.

Subscribe the Razorpay endpoint to payment.captured, order.paid and payment_link.paid in the matching test environment. Return to the mobile earnings view and refresh after a hosted dues checkout. Configure the webhook secret independently of the API key secret.

For Nginx, render apps/admin_web/hosting.conf.template using only ADMIN_HOST, ADMIN_CERT_FILE and ADMIN_KEY_FILE as envsubst variables so Nginx retains its own $uri variable. Copy the release output to /srv/civilconnect/admin-web. Configure port 80 to redirect to HTTPS at the hosting layer.
