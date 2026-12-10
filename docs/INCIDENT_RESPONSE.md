# CivilConnect Security Incident Response Runbook

## 1. Severity Classification
- **SEV-1 (Critical):** Suspected exposure of `SUPABASE_SERVICE_ROLE_KEY`, database credentials, `RAZORPAY_KEY_SECRET` / `RAZORPAY_WEBHOOK_SECRET`, unmasked Aadhaar PII leak, Super Admin compromise, or unauthorized financial disbursement/refund.
- **SEV-2 (High):** Admin AAL2 bypass attempt, OTP abuse / MSG91 quota spike, IDOR / unauthorized KYC document access, or privilege escalation attempt.
- **SEV-3 (Medium/Low):** Isolated XSS/CSV export anomaly, single-user account abuse, client dependency CVE alert.

## 2. Immediate Containment Playbook (First 15 Minutes)
1. **Enable Maintenance Mode (if active exploitation affects bookings/payments):**
   - Super Admin sets `app_config.maintenance_mode = {"enabled": true, "message": "Temporary security maintenance"}` via protected DB/Admin portal to halt new booking dispatches cleanly.
2. **Isolate Compromised Accounts / Administrators:**
   - Suspend compromised admin via Super Admin console (`manage_admin(target, false, '{}')`) or SQL; revoke active Supabase Auth sessions (`auth.admin.signOut(userId, 'global')`).
   - Suspend compromised worker/customer via `admin_toggle_user_status(user_id, false, reason)` and immediately force `labor_profiles.is_online = false`.
3. **Disable Exposed Keys / Webhooks:**
   - Execute provider credential rotation immediately per [CREDENTIAL_ROTATION.md](CREDENTIAL_ROTATION.md).

## 3. Forensic Triage Queries (Read-Only)
- Inspect immutable audit trail for unauthorized permission changes, refunds, KYC reviews, and settings updates:
  ```sql
  SELECT created_at, actor_id, action, entity_type, entity_id, old_data, new_data
  FROM public.audit_logs
  WHERE created_at >= NOW() - INTERVAL '24 hours'
  ORDER BY created_at DESC;
  ```
- Inspect anomalous financial events:
  ```sql
  SELECT id, booking_id, amount_paise, payment_method, payment_status, razorpay_payment_id, captured_at
  FROM public.payments
  WHERE created_at >= NOW() - INTERVAL '24 hours'
  ORDER BY created_at DESC;

  SELECT id, payment_id, amount_paise, status, initiated_by, processed_by, created_at
  FROM public.refunds
  ORDER BY created_at DESC LIMIT 50;
  ```

## 4. Recovery & Post-Incident Actions
- Verify double-entry ledger balance across all recent transactions using `verify_ledger_transaction_balance(id)`.
- Reconcile Razorpay settled captures and refunds against `payments`, `cash_settlements`, and `refunds`.
- Notify impacted parties per applicable Indian CERT-In / DPDP reporting timelines when confirmed PII/financial impact occurs.
- Add regression test cases to `supabase/tests/authorization.sql` and `test/security_hardening_test.dart`.
