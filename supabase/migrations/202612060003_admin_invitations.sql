create table public.admin_invitations(
 id uuid primary key default gen_random_uuid(), email text not null, invited_by uuid not null references public.profiles,
 expires_at timestamptz not null default now()+interval '24 hours', revoked_at timestamptz, accepted_at timestamptz,
 recipient uuid unique references auth.users, created_at timestamptz not null default now()
);
alter table public.admin_invitations enable row level security;
revoke all on public.admin_invitations from public,anon,authenticated;
grant select on public.admin_invitations to authenticated;
create policy invitation_owner on public.admin_invitations for select using(public.is_admin());

create function public.create_admin_invitation(address text) returns uuid language plpgsql security definer set search_path='' as $$
declare invitation uuid;
begin
 if not public.is_admin() then raise exception 'Access denied'; end if;
 if exists(select from auth.users where lower(email)=lower(trim(address))) then raise exception 'Existing identity'; end if;
 insert into public.admin_invitations(email,invited_by) values(lower(trim(address)),auth.uid()) returning id into invitation;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id) values(auth.uid(),'invite','administrator',invitation::text);
 return invitation;
end $$;

create function public.accept_admin_invitation() returns void language plpgsql security definer set search_path='' as $$
declare invitation public.admin_invitations;
begin
 select i.* into strict invitation from public.admin_invitations i join auth.users u on u.id=i.recipient and lower(u.email)=i.email
 where i.recipient=auth.uid() and i.accepted_at is null and i.revoked_at is null and i.expires_at>now()
 and u.invited_at is not null and u.email_confirmed_at is not null and length(u.encrypted_password)>0 for update of i;
 update public.profiles set role='admin',is_active=true where id=auth.uid() and role='customer';
 if not found then raise exception 'Account conflict'; end if;
 delete from public.customer_profiles where id=auth.uid();
 update public.admin_invitations set accepted_at=now() where id=invitation.id;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id) values(auth.uid(),'accept_invite','administrator',invitation.id::text);
end $$;

create function public.manage_admin(target uuid,active boolean,permissions text[]) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() or target=auth.uid() then raise exception 'Access denied'; end if;
 update public.profiles set is_active=active where id=target and role='admin';
 if not found then raise exception 'Administrator required'; end if;
 delete from public.admin_permissions where admin_id=target;
 insert into public.admin_permissions select target,unnest(permissions);
 insert into public.audit_logs(actor_id,action,entity_type,entity_id,new_data) values(auth.uid(),'set_permissions','administrator',target::text,jsonb_build_object('active',active,'permissions',permissions));
end $$;

create function public.revoke_admin_invitation(invitation uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Access denied'; end if;
 update public.admin_invitations set revoked_at=now() where id=invitation and accepted_at is null and revoked_at is null;
 if not found then raise exception 'Invitation unavailable'; end if;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id) values(auth.uid(),'revoke_invite','administrator',invitation::text);
end $$;

grant select on public.admin_permissions to authenticated;
create policy permission_owner on public.admin_permissions for select using(public.is_admin());
