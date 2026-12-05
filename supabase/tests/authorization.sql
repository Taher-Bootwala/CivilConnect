-- Run with psql -v ON_ERROR_STOP=1 against an isolated, fully migrated database.
begin;
do $$begin
 if has_column_privilege('authenticated','public.profiles','role','update')
 or has_column_privilege('authenticated','public.labor_profiles','kyc_status','update')
 or has_column_privilege('authenticated','public.bookings','start_otp_hash','select')
 or has_function_privilege('authenticated','public.capture_booking_payment(uuid,uuid,text,text,bigint)','execute')
 or has_function_privilege('anon','public.verified_phone_identity(text)','execute')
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
declare b uuid; w uuid:='11111111-0000-4000-8000-000000000002'; c uuid:='11111111-0000-4000-8000-000000000001'; tx uuid;
begin
 insert into public.bookings(booking_code,customer_id,labor_id,service_id,status,service_location,address_snapshot,problem_description,start_otp_hash)
 select 'ROLLBACK-CAPTURE-TEST',c,w,id,'PAYMENT_PENDING','POINT(72 23)','fixture','fixture','fixture' from public.services limit 1 returning id into b;
 insert into public.booking_quotes(booking_id,labor_id,labor_charge_paise,fixed_platform_fee_paise,commission_paise,total_customer_paise,net_labor_paise,status) values(b,w,10000,1000,1500,11000,8500,'approved');
 perform public.capture_booking_payment(b,w,null,null,null);
 perform public.capture_booking_payment(b,w,null,null,null);
 select id into strict tx from public.ledger_transactions where booking_id=b;
 perform public.verify_ledger_transaction_balance(tx);
 if (select platform_dues_paise from public.labor_profiles where id=w)<>2500 or (select count(*) from public.payments where booking_id=b)<>1 then raise exception 'Cash capture mismatch'; end if;
end $$;
do $$
declare s public.cash_settlements; w uuid:='11111111-0000-4000-8000-000000000002';
begin
 s:=public.begin_dues_payment(w);
 if (public.begin_dues_payment(w)).id<>s.id then raise exception 'Duplicate pending checkout'; end if;
 update public.cash_settlements set provider_link_id='fixture-link' where id=s.id;
 perform public.capture_dues_payment(s.settlement_ref,'fixture-link','fixture-payment',2500);
 perform public.capture_dues_payment(s.settlement_ref,'fixture-link','fixture-payment',2500);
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
end $$;
reset role;
insert into auth.users(id,raw_user_meta_data) values('11111111-0000-4000-8000-000000000004','{}');
update public.profiles set role='super_admin' where id='11111111-0000-4000-8000-000000000004';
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
end $$;
reset role;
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
