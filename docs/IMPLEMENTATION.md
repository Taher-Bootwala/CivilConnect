# Implementation handover

The database inventory covers 38 distinct baseline tables, two new administration tables and six forward migrations. Read ARCHITECTURE.md for outstanding work, DATABASE_MIGRATIONS.md before applying SQL, ROLE_PERMISSIONS.md for grants, ADMIN_SETUP.md for provisioning, SECURITY.md for release blockers, TESTING.md for results and ../DEPLOYMENT.md for build instructions.

## Backend functions

- msg91-otp verifies the provider response and binds a session to the verified Auth identity.
- dispatch-booking, respond-booking and verify-job enforce account eligibility on booking operations.
- quote-lifecycle and admin-dispute-resolution handle participant quotations and permission-gated arbitration.
- payment-handler creates gateway orders, opens dues payment links and verifies signed callbacks. PostgreSQL posts capture and settlement journals.
- payout-handler reads worker balance. Disbursements require a working provider.
- notification-dispatcher and send-worker-approval-email require server credentials.
- invite-admin checks the caller permission and binds the Auth invitation to its database record.

## Modified files

- `.github/workflows/ci.yml`
- `DEPLOYMENT.md`
- `lib/core/constants.dart`
- `lib/main.dart`
- `lib/screens/auth/phone_auth_screen.dart`
- `lib/screens/auth/professional_signup_screen.dart`
- `lib/services/cloudinary_service.dart`
- `lib/services/msg91_service.dart`
- `lib/services/supabase_service.dart`
- `pubspec.lock`
- `pubspec.yaml`
- `supabase/functions/admin-dispute-resolution/index.ts`
- `supabase/functions/dispatch-booking/index.ts`
- `supabase/functions/msg91-otp/index.ts`
- `supabase/functions/notification-dispatcher/index.ts`
- `supabase/functions/payment-handler/index.ts`
- `supabase/functions/payout-handler/index.ts`
- `supabase/functions/quote-lifecycle/index.ts`
- `supabase/functions/respond-booking/index.ts`
- `supabase/functions/send-worker-approval-email/index.ts`
- `supabase/functions/verify-job/index.ts`
- `test/widget_test.dart`

## New files

- `.env.example`
- `apps/admin_web/administrators.dart`
- `apps/admin_web/catalogue.dart`
- `apps/admin_web/hosting.conf.template`
- `apps/admin_web/main.dart`
- `docs/ADMIN_SETUP.md`
- `docs/ARCHITECTURE.md`
- `docs/DATABASE_MIGRATIONS.md`
- `docs/IMPLEMENTATION.md`
- `docs/ROLE_PERMISSIONS.md`
- `docs/SECURITY.md`
- `docs/TESTING.md`
- `lib/screens/account_dashboard.dart`
- `supabase/functions/invite-admin/index.ts`
- `supabase/migrations/202612060001_role_names.sql`
- `supabase/migrations/202612060002_authorization.sql`
- `supabase/migrations/202612060003_admin_invitations.sql`
- `supabase/migrations/202612060004_capture_payment.sql`
- `supabase/migrations/202612060005_review_and_catalogue.sql`
- `supabase/migrations/202612060006_dues_settlement.sql`
- `supabase/tests/authorization.sql`
