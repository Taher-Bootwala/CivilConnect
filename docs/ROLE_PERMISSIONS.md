# Role and Permission Matrix

## Application Roles (`public.user_role`)
| Role | Intended App | Public Registration | Operational Scope |
|---|---|---|---|
| `customer` | Mobile | Yes | Browse catalogue/banners, book/schedule services, approve/dispute quotes, pay online or cash, chat, rate, manage support tickets & profile |
| `worker` | Mobile | Yes (subject to review) | Onboarding/status gate; when `approved` + KYC `verified`: availability toggle, accept/progress jobs, submit itemized quotes, confirm cash, settle dues, view ledger balance |
| `admin` | Admin Web only | Never (invite-only) | Email + Password + mandatory TOTP `aal2`; access restricted strictly by rows in `public.admin_permissions` (deny-by-default) |
| `super_admin` | Admin Web only | Never (trusted DB bootstrap) | Email + Password + mandatory TOTP `aal2`; full administrative & configuration authority across all permissions |

## Granular Administrative Permission Catalog (`public.permissions`)
- **Overview**: `dashboard.view`
- **Workers**: `workers.view`, `workers.review`, `workers.manage`
- **Customers**: `customers.view`, `customers.manage`
- **Catalogue**: `catalog.manage`
- **Bookings & Disputes**: `bookings.view`, `bookings.manage`, `disputes.resolve`
- **Financials & Dues**: `financials.view`, `financials.refund`, `dues.manage`
- **Engagement & Reports**: `support.view`, `support.manage`, `banners.manage`, `notifications.manage`, `reports.view`
- **Super Admin & Security**: `audit.view`, `settings.manage`, `admins.manage`, `permissions.manage`

## Enforcement Layers
1. **PostgreSQL Auth Trigger (`handle_new_user`)**: Rejects `admin`, `super_admin`, or arbitrary roles during signup.
2. **PostgreSQL `can_admin(permission)`**: Requires `auth.jwt() ->> 'aal' = 'aal2'`, `amr` containing both `password` and `totp`, active `profiles.is_active = true`, and either `role = 'super_admin'` or an explicit row in `admin_permissions`.
3. **Edge Functions**: All privileged endpoints (`invite-admin`, `admin-dispute-resolution`, `admin-operations`) validate the bearer session and call `can_admin(...)` before executing mutations or writing audit records.
4. **Client Guards**: `apps/admin_web/lib/admin_guard.dart` hides unauthorized navigation items and blocks direct route rendering, backed by database RLS.
