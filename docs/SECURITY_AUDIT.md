# CivilConnect Security Audit Report (Sanitized Executive Summary)

> Detailed reproduction steps and sensitive internal diagnostics are maintained separately from this public repository in accordance with responsible disclosure practices. This document summarizes verified audit scope, methodology, confirmed vulnerabilities, remediation status, and residual configuration-dependent risks.

## 1. Audit Scope & Methodology
- **Repository:** `https://github.com/Taher-Bootwala/CivilConnect`
- **Inspected Layers:** Flutter Mobile (`lib/`), Flutter Web Administration Console (`apps/admin_web/`), Legacy Next.js Prototype (`admin-dashboard/`), Supabase Edge Functions (`supabase/functions/`), PostgreSQL Migrations & RLS (`supabase/migrations/`), Android Native Config (`android/`), Web Reverse Proxy Config (`apps/admin_web/hosting.conf.template`), and CI/CD Workflows (`.github/workflows/`).
- **Standards Applied:** OWASP Top 10, OWASP API Security Top 10, OWASP ASVS / MASVS, CWE classifications, Supabase & PostgreSQL RLS best practices, and Razorpay webhook/payment security guidance.
- **Safety Boundaries Followed:** No destructive tests were executed against production infrastructure, no raw secrets are published in any repository document, and Git history was not destructively rewritten.

## 2. Classification of Audit Results

### 2.1 Confirmed Vulnerabilities (Remediated in This Cycle)
| ID | Vulnerability Name | Severity | Component / Path | CWE | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **CV-01** | RBAC Super Admin Permission Escalation & Legacy Definer `search_path` / Anon Enumeration | Critical | `supabase/migrations/202612060007_platform_rbac_and_modules.sql`, `00007_worker_onboarding_and_notifications.sql`, `202612060002_authorization.sql`, `00003_functions_and_triggers.sql` | CWE-269, CWE-426, CWE-862 | Remediated (`202612110001_security_hardening.sql`) |
| **CV-02** | Razorpay `BK-` Payment Link Webhook Gap, Non-Constant-Time HMAC & Multi-Call Over-Refund | Critical | `supabase/functions/payment-handler/index.ts`, `admin-operations/index.ts`, `202612060004_capture_payment.sql` | CWE-345, CWE-208, CWE-362, CWE-840 | Remediated (Migration + Edge Functions) |
| **CV-03** | Job-Start 4-Digit OTP Unsalted SHA-256, Unlimited Brute Force & Partial Booking State Machine | Critical | `supabase/functions/dispatch-booking/index.ts`, `verify-job/index.ts`, `00003_functions_and_triggers.sql` | CWE-328, CWE-307, CWE-840 | Remediated (`start_otp_salt` + 5-try lockout + strict state graph) |
| **CV-04** | MSG91 OTP Pre-Confirmation of Arbitrary Request Email & Missing Send/Verify Rate Limits | High | `supabase/functions/msg91-otp/index.ts` | CWE-287, CWE-307 | Remediated (`consume_rate_limit` + synthetic anchor email) |
| **CV-05** | RLS Counterparty Profile PII Exposure, Worker Bank Columns Readability, Self-Service `labor_services` Bypass & Missing Storage RLS | High | `supabase/migrations/202612090001_fix_signup_and_profiles_rls.sql`, `00004_row_level_security.sql`, `00006_auxiliary_and_compliance.sql` | CWE-200, CWE-284, CWE-639, CWE-434 | Remediated (`202612110001_security_hardening.sql`) |
| **CV-06** | Dues Settlement Stale-Amount Reuse & Unconstrained Negative Dues Subtraction | High | `supabase/migrations/202612060006_dues_settlement.sql` | CWE-362, CWE-840 | Remediated (Constraint + refresh + balance guard) |
| **CV-07** | Hardcoded KYC Sample URLs, Missing Aadhaar Verhoeff Checksum & Pre-Signup Local State Persistence | High | `lib/screens/professional/kyc_submission_screen.dart`, `professional_signup_screen.dart`, `phone_auth_screen.dart`, `lib/services/supabase_service.dart` | CWE-287, CWE-359, CWE-434 | Remediated (`SecurityValidators`, RPC submission, post-auth caching) |
| **CV-08** | HTML Email Injection, Non-Constant-Time Service Bearer Checks, Wildcard CORS & Raw Error Leaks | High | All 12 `supabase/functions/*/index.ts` | CWE-79, CWE-209, CWE-942 | Remediated across all 12 Edge Functions |
| **CV-09** | Admin Portal CSV Formula Injection, Missing Idle Timeout, Weak Invite Password Validation & Exception Display | Medium | `apps/admin_web/lib/views/support_marketing_reports_view.dart`, `apps/admin_web/main.dart`, `administrators.dart`, admin views | CWE-1236, CWE-384, CWE-209 | Remediated (`sanitizeCsvCell`, 15m idle sign-out, 12+ char policy) |
| **CV-10** | Nginx Header Inheritance Drop on HTML/JS, Missing Android `allowBackup="false"` / Keystore Config, Unpinned CI Actions & Legacy Prototype Risk | Medium | `apps/admin_web/hosting.conf.template`, `android/app/src/main/AndroidManifest.xml`, `build.gradle.kts`, `.github/workflows/ci.yml`, `.gitignore`, `admin-dashboard/` | CWE-693, CWE-1188, CWE-921, CWE-1357 | Remediated across hosting, Android, CI, gitignore & legacy isolation |

### 2.2 Already-Secure Controls Verified During Audit
- Mobile welcome & login architecture removes Admin routes and enforces `application_status = 'approved'` + `kyc_status = 'verified'` server-side and in `lib/main.dart`.
- `apps/admin_web` enforces Supabase AAL2 TOTP MFA (`can_admin()` checking `aal = 'aal2'` and `amr` containing both `password` and `totp`), and `CloudinaryService.uploadKycDocument` blocks insecure unsigned KYC uploads.
- `double-entry` accounting calculates paise strictly in integer arithmetic on the backend, verified via `verify_ledger_transaction_balance()`.

### 2.3 Configuration-Dependent & Operational Residual Risks (Action Required Before Production)
1. **Git History & Provider Secret Rotation:** Commit `08d3382` contained placeholder strings in `DEPLOYMENT.md` and `payment-handler`, and earlier developer environments may have handled credentials outside Git. Operators MUST verify and rotate all live/staging secrets (`SUPABASE_SERVICE_ROLE_KEY`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `MSG91_AUTH_KEY`, `FCM_SERVER_KEY`, `BREVO_API_KEY`, `RESEND_API_KEY`) per [CREDENTIAL_ROTATION.md](CREDENTIAL_ROTATION.md).
2. **Staging Database Execution:** `psql` and `supabase` CLI were not present on the local Windows audit workstation, so `202612110001_security_hardening.sql` and `supabase/tests/authorization.sql` have been statically authored and reviewed, and must be executed against staging Postgres prior to production promotion.
3. **Production Aadhaar Provider & Private Signed URLs:** Client Verhoeff validation and masked DB persistence (`XXXX-XXXX-1234`) are enforced; connecting an authorized live UIDAI/KYC provider API inside a dedicated server Edge Function remains a release gate before automated onboarding.
4. **Release Keystore & CORS Origin Env Vars:** Operators must configure `android/key.properties` and Supabase secret `ALLOWED_ORIGINS` before signing production builds.
5. **Legacy Next.js Prototype (`admin-dashboard/`):** `npm audit` could not run automatically because `admin-dashboard/` lacks a `package-lock.json`; `admin-dashboard/package.json` now intentionally blocks `dev`/`build`/`start` to prevent accidental deployment.
