# Security findings

Rotate the previously committed MSG91 authentication key in MSG91 and configure its replacement only in Edge Function secrets. Earlier Git history and distributed app builds may retain the old credential.

The previous Auth trigger accepted administrative user metadata. The old profile and labor update policies covered role, KYC and financial columns. Migration 002 restricts those grants, disables legacy admins and places legacy active or previously submitted workers in review. Independently verify historical KYC provenance before approving any legacy record.

The Aadhaar form accepted an arbitrary six-digit value. The separate legacy upload screen supplied sample document URLs and the Cloudinary helper used an unsigned upload. The Aadhaar action is isolated. Reconnecting the approved verification provider and validating private storage, consent and audited reviewer access are release blockers.

The payment handler now requires a separate webhook signing secret and verifies both webhooks (`payment.captured`, `order.paid`, `payment_link.paid`) and client checkout HMAC signatures (`verify_online_payment`). Verify capture, retries, order expiry, charge reconciliation and payout behavior in staging. The prior payout handler simulated processed transfers. Production disbursement requires a provider-backed transfer and verified callback.

The public mobile app strictly isolates `customer` and `worker` identities, removes all administrative navigation/UI, and enforces worker approval (`approved` + `verified`) before exposing booking operations. Administrative actions require Email + Password + TOTP (`aal2`), active `profiles.is_active`, and explicit granular permissions in `admin_permissions` (or `super_admin`), backed by immutable entries in `audit_logs`.

Validate Auth rate limits, OTP abuse controls, session revocation, RLS and Storage across every client role before enabling production traffic.
