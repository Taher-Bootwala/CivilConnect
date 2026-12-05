alter table public.cash_settlements add column provider_link_id text unique, add column checkout_url text;

create function public.begin_dues_payment(worker uuid) returns public.cash_settlements language plpgsql security definer set search_path='' as $$
declare due bigint; s public.cash_settlements;
begin
 select platform_dues_paise into strict due from public.labor_profiles where id=worker for update;
 if due<=0 or not public.worker_eligible(worker) then raise exception 'Settlement unavailable'; end if;
 select * into s from public.cash_settlements where labor_id=worker and status='pending' and settlement_ref like 'CC-%' order by created_at limit 1;
 if not found then
 insert into public.cash_settlements(settlement_ref,labor_id,amount_paise) values('CC-'||gen_random_uuid(),worker,due) returning * into s;
 end if;
 return s;
end $$;

create function public.capture_dues_payment(ref text, link_id text, payment text, amount bigint) returns void language plpgsql security definer set search_path='' as $$
declare s public.cash_settlements; tx uuid; clearing uuid; receivable uuid;
begin
 select * into strict s from public.cash_settlements where settlement_ref=ref for update;
 if s.amount_paise is distinct from amount or s.provider_link_id is distinct from link_id or payment is null then raise exception 'Settlement mismatch'; end if;
 if s.status='captured' and s.razorpay_payment_id=payment then return; end if;
 if s.status<>'pending' then raise exception 'Settlement closed'; end if;
 select id into strict clearing from public.ledger_accounts where code='1000';
 select id into strict receivable from public.ledger_accounts where code='1100';
 insert into public.ledger_transactions(transaction_ref,transaction_type,actor_id,description) values(ref,'CASH_SETTLEMENT_DEPOSIT',s.labor_id,'Platform dues settlement') returning id into tx;
 insert into public.ledger_entries(transaction_id,account_id,debit_paise,credit_paise,labor_id)
 values(tx,clearing,amount,0,s.labor_id),(tx,receivable,0,amount,s.labor_id);
 perform public.verify_ledger_transaction_balance(tx);
 update public.labor_profiles set platform_dues_paise=platform_dues_paise-amount,is_cash_locked=platform_dues_paise-amount>=cash_limit_paise,updated_at=now() where id=s.labor_id;
 update public.cash_settlements set status='captured',razorpay_payment_id=payment,settled_at=now() where id=s.id;
end $$;
revoke all on function public.begin_dues_payment(uuid),public.capture_dues_payment(text,text,text,bigint) from public,anon,authenticated;
grant execute on function public.begin_dues_payment(uuid),public.capture_dues_payment(text,text,text,bigint) to service_role;
