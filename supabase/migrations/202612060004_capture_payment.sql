-- Service-only transaction for a verified gateway event or assigned worker cash receipt.
create function public.capture_booking_payment(booking uuid, worker uuid, gateway_order text, gateway_payment text, amount bigint)
returns void language plpgsql security definer set search_path='' as $$
declare b public.bookings; q public.booking_quotes; p public.payments; tx uuid; cash boolean:= gateway_order is null;
 dues bigint; line record; account uuid;
begin
 if not cash then
 select * into strict p from public.payments where razorpay_order_id=gateway_order;
 booking:=p.booking_id;
 end if;
 select * into strict b from public.bookings where id=booking for update;
 if cash then
 if b.labor_id is distinct from worker or not public.worker_eligible(worker) then raise exception 'Not assigned'; end if;
 if exists(select from public.payments where booking_id=b.id and payment_method='cash' and payment_status='captured') then return; end if;
 select * into strict q from public.booking_quotes where booking_id=b.id and status='approved';
 else
 select * into strict p from public.payments where razorpay_order_id=gateway_order for update;
 if p.amount_paise<>amount or p.currency<>'INR' or gateway_payment is null then raise exception 'Amount or reference mismatch'; end if;
 if p.payment_status='captured' and p.razorpay_payment_id=gateway_payment then return; end if;
 select * into strict q from public.booking_quotes where id=p.quote_id and booking_id=b.id and status='approved' and total_customer_paise=amount;
 end if;
 if b.status<>'PAYMENT_PENDING' then raise exception 'Booking is not awaiting payment'; end if;
 dues:=q.commission_paise+q.fixed_platform_fee_paise;
 if cash then
 insert into public.payments(booking_id,quote_id,amount_paise,payment_method,payment_status,cash_collected_confirmed_by_worker,captured_at)
 values(b.id,q.id,q.total_customer_paise,'cash','captured',true,now()) returning * into p;
 perform 1 from public.labor_profiles where id=worker for update;
 perform public.update_labor_cash_exposure(worker,dues,q.total_customer_paise);
 else
 update public.payments set payment_status='captured',captured_at=now(),razorpay_payment_id=gateway_payment where id=p.id;
 end if;
 insert into public.ledger_transactions(transaction_ref,transaction_type,booking_id,payment_id,description)
 values('TXN-'||p.id,(case when cash then 'BOOKING_CASH_COLLECTED' else 'BOOKING_ONLINE_PAYMENT' end)::public.journal_type,b.id,p.id,'Booking '||b.booking_code) returning id into tx;
 for line in select * from (values
 (case when cash then '1100' else '1000' end,case when cash then dues else p.amount_paise end,0::bigint),
 ('4000',0,q.commission_paise),('4100',0,q.fixed_platform_fee_paise),
 ('2000',0,case when cash then 0 else q.net_labor_paise end),
 ('2200',0,case when cash then 0 else q.tax_paise end)) as lines(code,debit,credit)
 where debit<>0 or credit<>0 loop
 select id into strict account from public.ledger_accounts where code=line.code;
 insert into public.ledger_entries(transaction_id,account_id,labor_id,customer_id,debit_paise,credit_paise)
 values(tx,account,case when line.code in ('1100','2000') then b.labor_id end,case when line.code='1000' then b.customer_id end,line.debit,line.credit);
 end loop;
 perform public.verify_ledger_transaction_balance(tx);
 update public.bookings set status=(case when cash then 'CLOSED' else 'PAID' end)::public.booking_status where id=b.id;
end $$;
revoke all on function public.capture_booking_payment(uuid,uuid,text,text,bigint) from public,anon,authenticated;
grant execute on function public.capture_booking_payment(uuid,uuid,text,text,bigint) to service_role;
