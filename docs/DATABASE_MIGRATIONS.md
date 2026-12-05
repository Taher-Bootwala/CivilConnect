# Database migration and preservation

Inventory derived from the checked-in SQL. The hosted schema, object grants, data volumes and migration history still require comparison using a read-only schema dump from the intended staging environment.

1. Back up the database, Auth and storage metadata. Restore into isolation. Identify whether the numbered migrations or full_schema_setup.sql created the database. Compare columns, constraints, triggers, policies, extensions and grants. Apply missing prerequisites including 20261103 before the role changes. Never apply both historical baselines together.
2. Reconcile duplicate phone/email identities and verify legacy admin and worker provenance. Plan service continuity for workers with open jobs. Migration 002 intentionally disables legacy administrator access and takes legacy online workers offline.
3. Apply `202612060001` through `202612060007` in order, committing each migration separately. The role enum rename retains existing IDs. New structures include `permissions`, `permission_templates`, `admin_permissions`, `admin_invitations`, `banners`, `support_messages`, and application review columns on `labor_profiles`. Historical quotes, journals and payments retain their IDs and amounts.
4. Run supabase/tests/authorization.sql and compare pre/post booking, quote and ledger counts and totals. Exercise Auth, MFA, payment retries, competing reviewers and signed storage access in staging. Restore the isolated backup to rehearse recovery before rollout.

## Baseline tables and columns

- **profiles** (00001) - id, role, full_name, phone, email, avatar_url, is_active, created_at, updated_at.
- **customer_profiles** (00001) - id, default_address, default_latitude, default_longitude, emergency_contact, strikes_count, outstanding_penalty_paise, created_at.
- **labor_profiles** (00001) - id, bio, experience_years, current_location, travel_radius_km, is_online, is_occupied, kyc_status, rating_avg, rating_count, bayesian_rating, completed_jobs_count, gross_cash_collected_paise, platform_dues_paise, cash_limit_paise, is_cash_locked, bank_account_number, bank_ifsc, bank_account_holder, upi_id, created_at, updated_at.
- **labor_kyc** (00001) - id, labor_id, id_type, id_number_masked, id_document_front_url, id_document_back_url, status, rejection_reason, reviewed_by, reviewed_at, submitted_at.
- **service_categories** (00001) - id, name, slug, icon_name, display_order, is_active, created_at.
- **services** (00001) - id, category_id, name, description, min_estimate_paise, max_estimate_paise, visiting_charge_paise, typical_duration_minutes, commission_percentage, fixed_platform_fee_paise, is_active, created_at, updated_at.
- **labor_services** (00001) - id, labor_id, service_id, is_verified.
- **bookings** (00001) - id, booking_code, customer_id, labor_id, service_id, status, dispatch_mode, dispatch_timeout_seconds, is_asap, scheduled_at, service_location, address_snapshot, address_landmark, problem_description, problem_photos, problem_voice_url, start_otp_hash, dispatched_at, accepted_at, on_the_way_at, arrived_at, work_started_at, work_completed_at, cancelled_at, cancelled_by, cancellation_reason, penalty_paise, created_at, updated_at.
- **booking_status_history** (00001) - id, booking_id, from_status, to_status, changed_by, reason, created_at.
- **booking_quotes** (00001) - id, booking_id, labor_id, version, labor_charge_paise, material_charge_paise, visiting_charge_paise, fixed_platform_fee_paise, commission_paise, tax_paise, total_customer_paise, net_labor_paise, explanation_note, before_photos, after_photos, material_receipt_photos, status, customer_response_note, created_at, responded_at.
- **disputes** (00001) - id, booking_id, quote_id, raised_by, reason, proposed_counter_amount_paise, status, revision_count, admin_resolution_note, resolved_by, resolved_at, created_at, updated_at.
- **ratings** (00001) - id, booking_id, customer_id, labor_id, rating_score, tags, review_text, created_at.
- **chat_messages** (00001) - id, booking_id, sender_id, message_text, media_url, is_read, created_at.
- **ledger_accounts** (00002) - id, code, name, account_type, description, is_active, created_at.
- **payments** (00002) - id, booking_id, quote_id, amount_paise, currency, payment_method, payment_status, razorpay_order_id, razorpay_payment_id, razorpay_signature, cash_collected_confirmed_by_worker, cash_collected_confirmed_by_customer, error_code, error_description, metadata, created_at, captured_at.
- **ledger_transactions** (00002) - id, transaction_ref, transaction_type, booking_id, payment_id, actor_id, description, metadata, posted_at.
- **ledger_entries** (00002) - id, transaction_id, account_id, labor_id, customer_id, debit_paise, credit_paise, created_at.
- **cash_settlements** (00002) - id, settlement_ref, labor_id, amount_paise, status, razorpay_order_id, razorpay_payment_id, razorpay_signature, settled_at, created_at.
- **labor_payouts** (00002) - id, payout_ref, labor_id, amount_paise, payout_method, bank_account, bank_ifsc, upi_id, razorpay_payout_id, status, failure_reason, created_at, processed_at.
- **refunds** (00002) - id, payment_id, booking_id, amount_paise, reason, status, razorpay_refund_id, initiated_by, created_at, processed_at.
- **device_tokens** (00006) - id, user_id, fcm_token, device_type, device_model, app_version, is_active, created_at, updated_at.
- **labor_availability** (00006) - id, labor_id, day_of_week, start_time, end_time, is_active, created_at.
- **labor_leaves** (00006) - id, labor_id, start_date, end_date, reason, created_at.
- **service_price_guide_items** (00006) - id, service_id, item_name, description, unit_of_measure, min_price_paise, max_price_paise, is_active, created_at.
- **labor_live_location** (00006) - id, labor_id, current_location, heading, speed_meters_per_sec, battery_level_percent, recorded_at.
- **booking_assignments** (00006) - id, booking_id, labor_id, dispatch_attempt_number, dispatched_at, responded_at, response_action, rejection_reason, expires_at.
- **notifications** (00006) - id, user_id, title, body, notification_type, data, is_read, created_at.
- **support_tickets** (00006) - id, ticket_number, booking_id, raised_by, category, subject, description, status, priority, resolution_notes, resolved_by, resolved_at, created_at, updated_at.
- **promo_codes** (00006) - id, code, description, discount_percentage, max_discount_paise, min_order_paise, valid_from, valid_until, max_uses, current_uses, is_active, created_at.
- **promo_redemptions** (00006) - id, promo_id, booking_id, customer_id, discount_applied_paise, redeemed_at.
- **saved_addresses** (00006) - id, customer_id, label, address_line, landmark, location, is_default, created_at.
- **saved_laborers** (00006) - id, customer_id, labor_id, created_at.
- **financial_adjustments** (00006) - id, adjustment_ref, labor_id, customer_id, amount_paise, direction, reason, authorized_by, created_at.
- **app_config** (00006) - key, value, description, updated_by, updated_at.
- **audit_logs** (00006) - id, actor_id, action, entity_type, entity_id, old_data, new_data, ip_address, created_at.
- **consent_records** (00006) - id, user_id, consent_type, version, ip_address, consented_at.
- **account_deletion_requests** (00006) - id, user_id, reason, status, scheduled_purge_date, requested_at.
- **email_notifications** (00007) - id, recipient_email, recipient_name, template_type, provider, status, subject, metadata, error_message, sent_at, created_at.

- **permissions** (`202612060007`) - code, module, description, created_at.
- **permission_templates** (`202612060007`) - name, description, permissions.
- **admin_permissions** (`202612060002` / `202612060007`) - admin_id, permission.
- **admin_invitations** (`202612060003`) - id, email, invited_by, expires_at, revoked_at, accepted_at, recipient, created_at.
- **banners** (`202612060007`) - id, title, subtitle, badge_text, image_url, target_role, action_route, display_order, is_active, starts_at, ends_at, created_by, created_at, updated_at.
- **support_messages** (`202612060007`) - id, ticket_id, sender_id, sender_role, message_text, is_internal, created_at.

The later profile migration adds first_name, last_name, gender, dob and age and allows a null phone for OAuth. Migration 002 adds application_status, review_reason and reviewed_at to labor_profiles. Migration 007 expands the RBAC permission catalog, adds `get_my_permissions()`, `admin_dashboard_summary()`, `admin_worker_applications()`, `admin_toggle_user_status()`, `admin_update_setting()`, `admin_update_support_ticket()`, `admin_adjust_dues()`, `cancel_booking()`, `update_customer_account()`, and `submit_professional_profile()`.

Migration 006 adds provider_link_id and checkout_url to cash_settlements. A signed payment_link.paid event records a balanced settlement and updates the worker's limit lock in one transaction.
