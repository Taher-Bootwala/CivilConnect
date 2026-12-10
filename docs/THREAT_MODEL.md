# CivilConnect Threat Model (STRIDE & Trust Boundary Architecture)

## 1. System Trust Boundaries
CivilConnect separates four independent identity domains sharing a single Supabase PostgreSQL backend:

1. **Untrusted / Public Mobile Client (`lib/`)** — Flutter app running on user-owned Android/iOS hardware. Holds only the public `SUPABASE_ANON_KEY`, end-user JWT (`aal1` or OAuth), and non-sensitive UI hints. Never contains admin routes, service-role keys, or Razorpay/MSG91 secrets.
2. **Restricted Administration Web Application (`apps/admin_web/`)** — Separate Flutter Web build served via HTTPS reverse proxy (`apps/admin_web/hosting.conf.template`). Requires Email + Password + enrolled TOTP MFA (`aal2`) and server-side RBAC (`admin_permissions` + `is_active`) before any dashboard data renders. Legacy Next.js prototype (`admin-dashboard/`) is explicitly decommissioned (`DEPRECATED_DO_NOT_DEPLOY.md`) and must never be deployed.
3. **Supabase Edge Functions (`supabase/functions/`)** — Trusted Deno runtime holding `SUPABASE_SERVICE_ROLE_KEY` and third-party API secrets (`RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `MSG91_AUTH_KEY`, `BREVO_API_KEY`, `RESEND_API_KEY`, `FCM_SERVER_KEY`).
4. **PostgreSQL & Storage Layer (`supabase/migrations/`)** — Final authoritative enforcement boundary via RLS, column-level `GRANT`/`REVOKE`, `SECURITY DEFINER` RPCs pinned with explicit `search_path`, immutability triggers, and private Storage object policies.
5. **External Providers** — Razorpay (orders, payment links, webhooks), MSG91 (WhatsApp OTP), Google OAuth (`io.supabase.civilhand://login-callback`), Brevo/Resend SMTP, Nominatim reverse geocoding, and Aadhaar KYC document storage.

## 2. Threat Actors
- **Unauthenticated Internet Attacker:** Probes public Edge Functions, RPCs (`lookup_login_email`, `check_worker_exists`), webhook endpoints, Git commit history, and hosting misconfigurations.
- **Malicious Customer:** Attempts negative pricing/counter-offers, cross-customer booking IDOR, counterparty worker phone scraping, skipping payment, or self-promoting to `worker`/`admin`/`super_admin`.
- **Unapproved or Suspended Worker:** Attempts to toggle online availability, claim jobs prior to KYC/admin approval, dump bank/location data, brute-force 4-digit customer job-start OTPs, or reset `platform_dues_paise` below zero.
- **Compromised / Over-Privileged Admin:** Attempts to escalate into Super Admin permissions (`admins.manage`, `settings.manage`, `financials.refund`, `dues.manage`, `audit.view`), deactivate the final Super Admin, exfiltrate full Aadhaar/bank numbers, inject CSV spreadsheet formulas (`CWE-1236`), or issue duplicate/over-100% refunds.

## 3. STRIDE Mitigations Summary

| STRIDE Category | Key Threats | Primary Implemented Controls |
| :--- | :--- | :--- |
| **Spoofing** | Role spoofing via signup metadata; email pre-confirmation on phone OTP; fake Razorpay webhooks | `handle_new_user()` allowlists `customer`/`worker`; `msg91-otp` uses synthetic `@phone.civilconnect.invalid` anchor; `payment-handler` uses constant-time HMAC-SHA256 verification over raw webhook body. |
| **Tampering** | Illegal booking state skips; client price tampering; audit/ledger alteration; CSV injection | `handle_booking_state_transition()` state-map trigger; server-computed quotes; `forbid_row_mutation()` trigger on `audit_logs`, `ledger_transactions`, `ledger_entries`, `consent_records`; `sanitizeCsvCell()`. |
| **Repudiation** | Silent admin moderation/permission edits; unsigned consents | Immutable `audit_logs` on all admin actions, KYC submissions, refunds, bookings cancellations, and Super Admin bootstrapping; immutable `consent_records`. |
| **Information Disclosure** | Counterparty phone/email leakage; admin reading bank numbers or unmasked Aadhaar; error leaks; Android backups | Removed `is_booking_counterparty` blanket `profiles` select; column-level `GRANT SELECT` excluding `bank_account_number`, `bank_ifsc`, `start_otp_hash`, `start_otp_salt`; masked Aadhaar (`XXXX-XXXX-1234`) enforced; `android:allowBackup="false"`. |
| **Denial of Service** | OTP/SMS toll fraud; booking flood; 4-digit OTP brute force | Server-side `consume_rate_limit()` buckets (`msg91-otp` phone & IP limits, `dispatch-booking` per-user limit); `verify-job` 5-attempt / 15-min lockout; `AbortSignal.timeout()` on outbound fetches. |
| **Elevation of Privilege** | Admin self-promotion to Super Admin; self-verified `labor_services`; incomplete MFA access | `super_admin_only` DB trigger + `manage_admin()` Super Admin check; `protect_final_super_admin()` trigger; AAL2 + `amr` (`password` + `totp`) enforced inside `can_admin()`; `labor_services` client DML revoked. |
