create table public.admin_permissions (
 admin_id uuid references public.profiles on delete cascade,
 permission text check(permission in ('workers.review','catalog.manage','disputes.resolve')),
 primary key(admin_id,permission)
);
alter table public.admin_permissions enable row level security;
revoke all on public.admin_permissions from anon, authenticated;
alter table public.labor_profiles add column application_status text not null default 'draft'
 check(application_status in ('draft','pending_review','under_review','correction_required','approved','rejected')),
 add column review_reason text, add column reviewed_at timestamptz;
-- Historical verification could be self-asserted under the previous grants.
update public.labor_profiles set application_status='pending_review',is_online=false where kyc_status <> 'pending' or is_online;
-- Require independent re-provisioning of legacy administrators.
update public.profiles set is_active=false where role='admin';

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path='' as $$
declare requested text := coalesce(new.raw_user_meta_data->>'role','customer');
begin
 if requested not in ('customer','worker','professional') then raise exception 'Invalid account type'; end if;
 insert into public.profiles(id,role,full_name,email,phone,avatar_url)
 values(new.id,(case when requested='professional' then 'worker' else requested end)::public.user_role,
 coalesce(new.raw_user_meta_data->>'full_name',new.raw_user_meta_data->>'name',''),nullif(new.email,''),nullif(new.phone,''),new.raw_user_meta_data->>'avatar_url');
 if requested='customer' then insert into public.customer_profiles(id) values(new.id);
 else insert into public.labor_profiles(id) values(new.id); end if;
 return new;
end $$;
drop trigger on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
insert into public.customer_profiles(id) select id from public.profiles where role='customer' on conflict do nothing;
insert into public.labor_profiles(id) select id from public.profiles where role='worker' on conflict do nothing;

create function public.can_admin(p_permission text) returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(auth.jwt()->>'aal'='aal2' and auth.jwt()->'amr' @> '[{"method":"password"},{"method":"totp"}]'::jsonb and exists(
 select from public.profiles p where p.id=auth.uid() and p.is_active and
 (p.role='super_admin' or (p.role='admin' and exists(select from public.admin_permissions a where a.admin_id=p.id and a.permission=p_permission)))),false)
$$;
create or replace function public.is_admin() returns boolean language sql stable as $$select public.can_admin('super.only')$$;
create function public.worker_eligible(p_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from public.profiles p join public.labor_profiles l using(id) where id=p_id and p.role='worker' and p.is_active and l.application_status='approved' and l.kyc_status='verified')
$$;
drop policy if exists "Users can view all active profiles" on public.profiles;
revoke insert,update,delete,truncate on public.profiles,public.customer_profiles,public.labor_profiles,public.labor_kyc,public.bookings,public.booking_quotes,public.disputes,public.audit_logs from public,anon,authenticated;
grant update(full_name,first_name,last_name,gender,dob,age,avatar_url) on public.profiles to authenticated;
create policy private_worker_rows on public.labor_profiles as restrictive for select using(id=auth.uid() or public.can_admin('workers.review'));
create policy reviewers on public.labor_profiles for select using(public.can_admin('workers.review'));
create policy eligible_booking_reader on public.bookings as restrictive for select using(
 (customer_id=auth.uid() and exists(select from public.profiles p where p.id=auth.uid() and p.role='customer' and p.is_active))
 or (labor_id=auth.uid() and public.worker_eligible(auth.uid())) or public.is_admin());
revoke select on public.bookings from public,anon,authenticated;
grant select(id,booking_code,service_id,status,customer_id,labor_id,scheduled_at,address_snapshot,problem_description,created_at,updated_at) on public.bookings to authenticated;
revoke all on function public.update_labor_cash_exposure(uuid,bigint,bigint),public.find_nearby_eligible_pros(double precision,double precision,uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.update_labor_cash_exposure(uuid,bigint,bigint),public.find_nearby_eligible_pros(double precision,double precision,uuid,integer,integer) to service_role;
create function public.set_availability(online boolean, location_point text) returns void language plpgsql security definer set search_path=public,extensions as $$
begin
 update public.labor_profiles set is_online=online,current_location=coalesce(location_point::geography,current_location)
 where id=auth.uid() and public.worker_eligible(id) and (not online or (not is_cash_locked and not is_occupied));
 if not found then raise exception 'Availability restricted'; end if;
end $$;
create function public.review_worker(worker uuid,expected text,decision text,reason text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.can_admin('workers.review') or worker=auth.uid() then raise exception 'Access denied'; end if;
 if expected not in ('under_review','pending_review') or decision not in ('under_review','approved','rejected','correction_required')
 or (decision in ('rejected','correction_required') and nullif(trim(reason),'') is null) then raise exception 'Invalid review'; end if;
 update public.labor_profiles set application_status=decision,review_reason=reason,reviewed_at=now() where id=worker and application_status=expected
 and (decision<>'approved' or (kyc_status='verified' and exists(select from public.labor_kyc k where k.labor_id=worker and k.id_type='aadhaar' and k.status='verified' and k.reviewed_by is not null)));
 if not found then raise exception 'Review changed or verification incomplete'; end if;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id,old_data,new_data) values(auth.uid(),'review','worker',worker::text,to_jsonb(expected),to_jsonb(decision));
 insert into public.notifications(user_id,title,body,notification_type) values(worker,'Application updated',concat(decision,' ',reason),'application_review');
end $$;

create function public.verified_phone_identity(mobile text) returns jsonb language sql stable security definer set search_path='' as $$
select jsonb_build_object('id',u.id,'email',u.email,'role',p.role,'active',p.is_active)
from auth.users u join public.profiles p using(id) where ltrim(u.phone,'+')=ltrim(mobile,'+') and u.phone_confirmed_at is not null
$$;
revoke all on function public.verified_phone_identity(text) from public,anon,authenticated;
grant execute on function public.verified_phone_identity(text) to service_role;
CREATE OR REPLACE FUNCTION public.find_nearby_eligible_pros(
  p_latitude DOUBLE PRECISION,
  p_longitude DOUBLE PRECISION,
  p_service_id UUID,
  p_max_distance_meters INT DEFAULT 20000,
  p_limit INT DEFAULT 20
)
RETURNS TABLE (
  labor_id UUID,
  full_name TEXT,
  phone TEXT,
  avatar_url TEXT,
  rating_avg NUMERIC(3, 2),
  rating_count INT,
  bayesian_rating NUMERIC(3, 2),
  completed_jobs_count INT,
  distance_meters DOUBLE PRECISION,
  visiting_charge_paise BIGINT
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    lp.id AS labor_id,
    p.full_name,
    null::text,
    p.avatar_url,
    lp.rating_avg,
    lp.rating_count,
    lp.bayesian_rating,
    lp.completed_jobs_count,
    ST_Distance(
      lp.current_location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography
    ) AS distance_meters,
    s.visiting_charge_paise
  FROM public.labor_profiles lp
  JOIN public.profiles p ON p.id = lp.id
  JOIN public.labor_services ls ON ls.labor_id = lp.id
  JOIN public.services s ON s.id = ls.service_id
  WHERE ls.service_id = p_service_id
    AND lp.application_status='approved' AND lp.is_online = TRUE
    AND lp.is_occupied = FALSE
    AND lp.is_cash_locked = FALSE
    AND lp.kyc_status = 'verified'
    AND p.is_active = TRUE
    AND ST_DWithin(
      lp.current_location,
      ST_SetSRID(ST_MakePoint(p_longitude, p_latitude), 4326)::geography,
      LEAST(p_max_distance_meters, lp.travel_radius_km * 1000)
    )
  ORDER BY
    lp.bayesian_rating DESC,
    distance_meters ASC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

