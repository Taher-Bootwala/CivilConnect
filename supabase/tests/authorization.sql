-- Run with psql -v ON_ERROR_STOP=1 against an isolated, fully migrated database.
begin;
do $$begin
 if has_column_privilege('authenticated','public.profiles','role','update')
 or has_column_privilege('authenticated','public.labor_profiles','kyc_status','update')
 or has_column_privilege('authenticated','public.labor_profiles','bank_account_number','select')
 or has_column_privilege('authenticated','public.labor_profiles','bank_ifsc','select')
 or has_column_privilege('authenticated','public.bookings','start_otp_hash','select')
 or has_column_privilege('authenticated','public.bookings','start_otp_salt','select')
 or has_function_privilege('authenticated','public.capture_booking_payment(uuid,uuid,text,text,bigint)','execute')
 or has_function_privilege('authenticated','public.consume_rate_limit(text,integer,integer,integer)','execute')
 or has_function_privilege('anon','public.verified_phone_identity(text)','execute')
 or has_function_privilege('anon','public.check_worker_exists(text,text)','execute')
 or has_table_privilege('authenticated','public.ledger_entries','insert')
 or has_table_privilege('authenticated','public.audit_logs','delete')
 then raise exception 'Unsafe client grant'; end if;
end $$;
-- Disposable fixture identities, rolled back with the transaction.
insert into auth.users(id,raw_user_meta_data) values
 ('11111111-0000-4000-8000-000000000001','{"role":"customer"}'),
 ('11111111-0000-4000-8000-000000000002','{"role":"worker"}');
do $$begin
 begin
 insert into auth.users(id,raw_user_meta_data) values('11111111-0000-4000-8000-000000000003','{"role":"admin"}');
 raise exception 'Unexpected privileged signup' using errcode='XX000';
 exception when raise_exception then if sqlerrm <> 'Invalid account type' then raise; end if; end;
end $$;
-- Exercise one cash capture twice and verify a single balanced journal.
update public.labor_profiles set kyc_status='verified',application_status='approved' where id='11111111-0000-4000-8000-000000000002';
do $$
declare b uuid; w uuid:='11111111-0000-4000-8000-000000000002'; c uuid:='11111111-0000-4000-8000-000000000001'; tx uuid; p_id uuid;
begin
 insert into public.bookings(booking_code,customer_id,labor_id,service_id,status,service_location,address_snapshot,problem_description,start_otp_hash)
 select 'ROLLBACK-CAPTURE-TEST',c,w,id,'PAYMENT_PENDING','POINT(72 23)','fixture','fixture','fixture' from public.services limit 1 returning id into b;
 insert into public.booking_quotes(booking_id,labor_id,labor_charge_paise,fixed_platform_fee_paise,commission_paise,total_customer_paise,net_labor_paise,status) values(b,w,10000,1000,1500,11000,8500,'approved');
 perform public.capture_booking_payment(b,w,null,null,null);
 perform public.capture_booking_payment(b,w,null,null,null);
 select id into strict tx from public.ledger_transactions where booking_id=b;
 perform public.verify_ledger_transaction_balance(tx);
 if (select platform_dues_paise from public.labor_profiles where id=w)<>2500 or (select count(*) from public.payments where booking_id=b)<>1 then raise exception 'Cash capture mismatch'; end if;

 -- Verify over-refund trigger blocks cumulative refunds exceeding captured amount
 select id into strict p_id from public.payments where booking_id=b limit 1;
 insert into public.refunds(payment_id,booking_id,amount_paise,reason,status,initiated_by) values(p_id,b,6000,'Partial 1','processed',c);
 begin
  insert into public.refunds(payment_id,booking_id,amount_paise,reason,status,initiated_by) values(p_id,b,6000,'Over refund','pending',c);
  raise exception 'Over-refund unexpectedly allowed' using errcode='XX000';
 exception when raise_exception then if sqlerrm not like 'Total refunds%' then raise; end if; end;
end $$;
do $$
declare s public.cash_settlements; s2 public.cash_settlements; w uuid:='11111111-0000-4000-8000-000000000002';
begin
 s:=public.begin_dues_payment(w);
 if (public.begin_dues_payment(w)).id<>s.id then raise exception 'Duplicate pending checkout'; end if;
 -- Simulate dues changing before payment; stale link must be superseded
 update public.labor_profiles set platform_dues_paise=3000 where id=w;
 s2:=public.begin_dues_payment(w);
 if s2.id=s.id or s2.amount_paise<>3000 then raise exception 'Stale settlement link reused after balance change'; end if;
 update public.cash_settlements set provider_link_id='fixture-link' where id=s2.id;
 perform public.capture_dues_payment(s2.settlement_ref,'fixture-link','fixture-payment',3000);
 perform public.capture_dues_payment(s2.settlement_ref,'fixture-link','fixture-payment',3000);
 if (select platform_dues_paise from public.labor_profiles where id=w)<>0 then raise exception 'Settlement applied incorrectly'; end if;
end $$;
update public.labor_profiles set kyc_status='pending',application_status='draft' where id='11111111-0000-4000-8000-000000000002';
select set_config('request.jwt.claims','{"sub":"11111111-0000-4000-8000-000000000002","aal":"aal1"}',true);
set local role authenticated;
do $$begin
 if public.is_admin() or public.can_admin('workers.review') then raise exception 'Missing assurance accepted'; end if;
end $$;
do $$begin
 if (select count(*) from public.profiles where id in ('11111111-0000-4000-8000-000000000001','11111111-0000-4000-8000-000000000002'))<>1 then raise exception 'Cross-account visibility'; end if;
 if public.worker_eligible(auth.uid()) then raise exception 'Draft worker eligible'; end if;
 begin
 perform public.set_availability(true,null);
 raise exception 'Pending worker online' using errcode='XX000';
 exception when raise_exception then if sqlerrm <> 'Availability restricted' then raise; end if; end;
 -- Raw Aadhaar & placeholder KYC URLs rejected
 begin
  perform public.submit_kyc_application('aadhaar','999999990019','https://res.cloudinary.com/t4b7frhl/image/upload/sample_doc_front.jpg',null);
  raise exception 'Unsafe raw Aadhaar accepted' using errcode='XX000';
 exception when raise_exception then if sqlerrm not like 'Full Aadhaar%' then raise; end if; end;
end $$;
reset role;
-- Append-only ledger & audit log guard test (statement + populated row)
do $$
declare a_id uuid;
begin
 insert into public.audit_logs(action,entity_type,entity_id) values('test_event','audit','fixture') returning id into a_id;
 begin
  delete from public.audit_logs where id = a_id;
  raise exception 'Audit log deletion permitted' using errcode='XX000';
 exception when raise_exception then if sqlerrm not like 'Table audit_logs is append-only%' then raise; end if; end;
end $$;
insert into auth.users(id,raw_user_meta_data) values('11111111-0000-4000-8000-000000000004','{}'),
 ('11111111-0000-4000-8000-000000000005','{}');
update public.profiles set role='super_admin' where id='11111111-0000-4000-8000-000000000004';
update public.profiles set role='admin',is_active=true where id='11111111-0000-4000-8000-000000000005';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-0000-4000-8000-000000000004","aal":"aal2","amr":[{"method":"password"},{"method":"totp"}]}',true);
do $$
declare inv uuid; perms text[];
begin
 if not public.is_admin() then raise exception 'Super admin MFA rejected'; end if;
 perms:=public.get_my_permissions();
 if not ('settings.manage' = any(perms) and 'workers.review' = any(perms) and 'admins.manage' = any(perms)) then raise exception 'Super admin permission catalog incomplete'; end if;
 perform public.admin_update_setting('maintenance_mode','{"enabled":false,"message":"ok"}'::jsonb);
 inv:=public.create_admin_invitation('rollback-test@example.invalid');
 perform public.revoke_admin_invitation(inv);
 if not exists(select from public.admin_invitations where id=inv and revoked_at is not null) then raise exception 'Invitation revocation failed'; end if;
 -- Reserved super_admin_only permissions cannot be granted to ordinary admin
 begin
  perform public.manage_admin('11111111-0000-4000-8000-000000000005',true,array['admins.manage']);
  raise exception 'Super admin permission granted to regular admin' using errcode='XX000';
 exception when raise_exception then if sqlerrm not like '%reserved strictly for Super Admin' then raise; end if; end;
end $$;
reset role;
do $$
declare r record;
begin
 -- Ensure fixture super_admin is the sole active super_admin inside this rollback transaction
 for r in select id from public.profiles where role::text='super_admin' and is_active=true and id<>'11111111-0000-4000-8000-000000000004' loop
  update public.profiles set is_active=false where id=r.id;
 end loop;
 -- Final active super_admin cannot be deactivated
 begin
  update public.profiles set is_active=false where id='11111111-0000-4000-8000-000000000004';
  raise exception 'Last super admin deactivated' using errcode='XX000';
 exception when raise_exception then if sqlerrm not like '%final active Super Admin%' then raise; end if; end;
end $$;
do $$begin
 -- Customer/Worker cannot invoke privileged admin RPCs directly
 perform set_config('request.jwt.claims','{"sub":"11111111-0000-4000-8000-000000000001","aal":"aal1"}',true);
 set local role authenticated;
 begin
  perform public.admin_update_setting('maintenance_mode','{"enabled":true}'::jsonb);
  raise exception 'Customer bypassed settings guard' using errcode='XX000';
 exception when raise_exception then if sqlerrm <> 'Access denied' then raise; end if; end;
 begin
  perform public.admin_toggle_user_status('11111111-0000-4000-8000-000000000002',false,'abuse');
  raise exception 'Customer bypassed moderation guard' using errcode='XX000';
 exception when raise_exception then if sqlerrm <> 'Access denied' then raise; end if; end;
end $$;
rollback;
