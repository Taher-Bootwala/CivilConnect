# CivilConnect Architecture

CivilConnect separates public marketplace mobile workflows from privileged platform administration across two independent Flutter entry points connected to one shared Supabase backend:

## 1. Application A — CivilConnect Mobile (`lib/main.dart`)
- **Authoritative Role Gate**: Reads `profiles.role`, `profiles.is_active`, and `labor_profiles.application_status` / `kyc_status` from PostgreSQL after authentication.
- **Supported Mobile Roles**: Strictly `customer` and `worker`. Any `admin` or `super_admin` credential is rejected with a generic denial message and never mounts mobile screens or administrative links.
- **Customer Shell** (`lib/screens/customer/customer_shell.dart`): 4-tab layout (**Home**, **Bookings**, **Support**, **Profile**) + notifications sheet, promotional banners (`banners`), category & service search, ASAP / +30-minute scheduled dispatch, Bayesian-ranked nearby pro browsing, Start OTP reveal, itemized quote review (`QuoteApprovalSheet`), hosted Razorpay online checkout or cash payment flow, masked chat (`ChatScreen`), support ticket threads (`support_messages`), cancellation, and post-job rating (`RatingReviewSheet`).
- **Worker Partner Console** (`lib/screens/professional/worker_shell.dart` + `lib/screens/professional/application_status_screen.dart`):
  - Enforces onboarding gate for `draft`, `pending_review`, `under_review`, `correction_required` (bio resubmission via `resubmit_professional`), `rejected`, and suspended accounts.
  - Approved + KYC-verified workers access 4 dedicated tabs (**Home**, **Jobs**, **Earnings**, **Profile**): GPS-backed online/offline switch (`set_availability`), platform dues vs exposure bar with Razorpay dues checkout, swipe-to-progress job transitions (`accept`/`on_the_way`/`arrive`/`start_work`/`complete_work`), itemized quote submission, cash collection confirmation, withdrawable ledger balance, and settlement history.
- **Preserved Auth & Aadhaar Flows**: Existing 5-banner onboarding carousel (`WelcomeScreen`), 4-step Customer & Professional registration (`PhoneAuthScreen`, `ProfessionalSignupScreen`), Android `AccountManager` Google account picker + Supabase OAuth when enabled, MSG91 WhatsApp OTP, and Step 3 Aadhaar verification remain preserved intact.

## 2. Application B — CivilConnect Administration (`apps/admin_web/main.dart`)
- **Deployable Flutter Web Console** on a dedicated configurable HTTPS origin (`admin.<domain>`).
- **Zero Public Signup / Zero Social Login**: Password sign-in + mandatory Supabase TOTP MFA (`aal2`), invitation-only Admin onboarding (`invite-admin`), and password recovery.
- **Modular Permission-Gated Console** (`apps/admin_web/lib/`):
  - `DashboardView` (`dashboard.view`)
  - `WorkerApplicationsView` (`workers.review` — masked applicant review, never exposes raw Aadhaar numbers/documents)
  - `UsersDirectoryView` (`workers.view`/`workers.manage`, `customers.view`/`customers.manage`)
  - `Catalogue` (`catalog.manage`)
  - `BookingsDisputesView` (`bookings.view`/`bookings.manage`, `disputes.resolve`)
  - `FinancialsView` (`financials.view`/`financials.refund`/`dues.manage`)
  - `SupportTicketsAdminView`, `BannersAdminView`, `NotificationsBroadcastView`, `ReportsExportView`
  - `Administrators`, `PermissionsMatrixView`, `PlatformSettingsView` (`maintenance_mode`, `cash_limit_paise`, fees, advance rules), and `AuditLogsView`

## 3. Shared Supabase Backend (`supabase/`)
- PostgreSQL + PostGIS schema across 38 baseline tables + RBAC (`permissions`, `admin_permissions`, `permission_templates`, `admin_invitations`) + operational modules (`banners`, `support_messages`, `app_config` settings).
- Row Level Security enforces `aal2` (`password` + `totp`), active account status, participant isolation, and granular `can_admin(permission)` checks.
- Edge Functions handle MSG91 OTP binding, booking dispatch/verification, quote arbitration, Razorpay orders/payment links/webhooks/refunds, payouts, admin invitations, notifications, and approval emails.
