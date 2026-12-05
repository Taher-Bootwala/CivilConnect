drop policy reviewers on public.labor_profiles;
drop policy private_worker_rows on public.labor_profiles;
create policy private_worker_rows on public.labor_profiles as restrictive for select using(id=auth.uid());
create function public.review_queue() returns table(id uuid,application_status text,kyc_status public.kyc_status)
language sql stable security definer set search_path='' as $$
 select l.id,l.application_status,l.kyc_status from public.labor_profiles l where public.can_admin('workers.review')
 and l.application_status in ('pending_review','under_review') order by l.created_at,l.id limit 100
$$;
create policy catalogue_editor_category on public.service_categories for all using(public.can_admin('catalog.manage')) with check(public.can_admin('catalog.manage'));
create policy catalogue_editor_service on public.services for all using(public.can_admin('catalog.manage')) with check(public.can_admin('catalog.manage'));
revoke update,insert,delete,truncate on public.services,public.service_categories from public,anon,authenticated;
grant update(name,description,min_estimate_paise,max_estimate_paise,visiting_charge_paise,category_id,is_active),insert(name,description,min_estimate_paise,max_estimate_paise,visiting_charge_paise,category_id,is_active) on public.services to authenticated;
grant update(name,slug,display_order,icon_name,is_active),insert(name,slug,display_order,icon_name,is_active) on public.service_categories to authenticated;
create function public.audit_catalogue() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.audit_logs(actor_id,action,entity_type,entity_id,old_data,new_data) values(auth.uid(),tg_op,tg_table_name,new.id::text,to_jsonb(old),to_jsonb(new));
 return new;
end $$;
create trigger category_audit after insert or update on public.service_categories for each row execute function public.audit_catalogue();
create trigger service_audit after insert or update on public.services for each row execute function public.audit_catalogue();

-- Legacy broad policies exist under two sets of names. Limit writes at the grant layer.
revoke insert,update,delete,truncate on public.notifications,public.support_tickets from public,anon,authenticated;
grant update(is_read) on public.notifications to authenticated;
grant insert(ticket_number,raised_by,subject,description,category) on public.support_tickets to authenticated;
drop trigger if exists trg_labor_kyc_approved on public.labor_profiles;
create function public.queue_approval_email() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.application_status='approved' and old.application_status<>'approved' then
 insert into public.email_notifications(recipient_email,recipient_name,template_type,subject,metadata)
 select email,full_name,'worker_approved','Your professional application has been approved',jsonb_build_object('labor_id',new.id) from public.profiles where id=new.id and email is not null;
 end if;
 return new;
end $$;
create trigger trg_application_approved after update of application_status on public.labor_profiles for each row execute function public.queue_approval_email();

alter table public.services add constraint valid_catalogue_price_range check
(min_estimate_paise>=0 and max_estimate_paise>=min_estimate_paise and visiting_charge_paise>=0) not valid;

create function public.resubmit_professional(corrected_bio text) returns void language plpgsql security definer set search_path='' as $$
begin
 if coalesce(length(trim(corrected_bio)),0) not between 1 and 1500 then raise exception 'Enter a professional description'; end if;
 update public.labor_profiles set bio=trim(corrected_bio),application_status='pending_review',review_reason=null,updated_at=now()
 where id=auth.uid() and application_status='correction_required' and exists(select from public.profiles p where p.id=auth.uid() and p.is_active and p.role='worker');
 if not found then raise exception 'Correction unavailable'; end if;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id) values(auth.uid(),'resubmit','worker',auth.uid()::text);
end $$;

-- TRUNCATE bypasses row policies. Remove inherited client grants on application tables.
revoke truncate on
  public.account_deletion_requests,
  public.app_config,
  public.audit_logs,
  public.booking_assignments,
  public.booking_quotes,
  public.booking_status_history,
  public.bookings,
  public.cash_settlements,
  public.chat_messages,
  public.consent_records,
  public.customer_profiles,
  public.device_tokens,
  public.disputes,
  public.email_notifications,
  public.financial_adjustments,
  public.labor_availability,
  public.labor_kyc,
  public.labor_leaves,
  public.labor_live_location,
  public.labor_payouts,
  public.labor_profiles,
  public.labor_services,
  public.ledger_accounts,
  public.ledger_entries,
  public.ledger_transactions,
  public.notifications,
  public.payments,
  public.profiles,
  public.promo_codes,
  public.promo_redemptions,
  public.ratings,
  public.refunds,
  public.saved_addresses,
  public.saved_laborers,
  public.service_categories,
  public.service_price_guide_items,
  public.services,
  public.support_tickets
from public,anon,authenticated;

-- Historical KYC document URLs stay service-only until audited document review is available.
revoke select on public.labor_kyc from public,anon,authenticated;
grant select(id,labor_id,id_type,status,rejection_reason,submitted_at,reviewed_at) on public.labor_kyc to authenticated;
-- Ratings must refer to the reviewer's completed booking and assigned professional.
create policy completed_job_rating on public.ratings for insert to authenticated with check(
 customer_id=auth.uid() and exists(select from public.bookings b where b.id=ratings.booking_id and b.customer_id=auth.uid() and b.labor_id=ratings.labor_id and b.status in ('PAID','CLOSED'))
);
alter function public.update_labor_bayesian_rating() security definer;
alter function public.update_labor_bayesian_rating() set search_path='';
