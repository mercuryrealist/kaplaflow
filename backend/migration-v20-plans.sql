begin;
create table kf_admin_private.plans(
 business_id uuid primary key references public.kf_businesses(id) on delete cascade,
 mode text not null check(mode in ('legacy','starter','pro')),
 updated_at timestamptz not null default now()
);
alter table kf_admin_private.plans enable row level security;
revoke all on kf_admin_private.plans from public,anon,authenticated;
insert into kf_admin_private.plans(business_id,mode) select id,'legacy' from public.kf_businesses;
create table kf_admin_private.plan_audit(
 id bigint generated always as identity primary key,business_id uuid not null,
 actor uuid references auth.users(id) on delete set null,old_mode text,new_mode text not null,created_at timestamptz not null default now()
);
alter table kf_admin_private.plan_audit enable row level security;
revoke all on kf_admin_private.plan_audit from public,anon,authenticated;
revoke all on sequence kf_admin_private.plan_audit_id_seq from public,anon,authenticated;
create function kf_admin_private.plan_state(p_business uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('mode',coalesce(p.mode,'trial'),'trial_ends_at',b.created_at+interval '14 days','subscription_status',coalesce(s.status,'unassigned'),'subscription_ends_on',s.ends_on,
 'pro',case when p.mode='legacy' then true when p.mode='starter' then false when p.mode='pro' then coalesce(s.status in ('active','pilot') and (s.ends_on is null or s.ends_on >= (now() at time zone 'Europe/Istanbul')::date),false) else now()<b.created_at+interval '14 days' end)
 from public.kf_businesses b left join kf_admin_private.plans p on p.business_id=b.id left join kf_admin_private.subscriptions s on s.business_id=b.id where b.id=p_business
$$;
create function kf_admin_private.plan_read(p_business uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not (kf_admin_private.is_admin() or exists(select 1 from public.kf_businesses where id=p_business and owner_id=auth.uid())) then raise exception 'Authorization required' using errcode='42501';end if;
 return kf_admin_private.plan_state(p_business);
end $$;
create function kf_admin_private.plan_write(p_business uuid,p_mode text) returns void language plpgsql security definer set search_path='' as $$
declare prev text;
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_mode is null or p_mode not in ('starter','pro','legacy') then raise exception 'Invalid plan' using errcode='22023';end if;
 perform 1 from public.kf_businesses where id=p_business for update;
 if not found then raise exception 'Business not found' using errcode='22023';end if;
 select mode into prev from kf_admin_private.plans where business_id=p_business;
 if p_mode='legacy' and coalesce(prev,'')<>'legacy' then raise exception 'Legacy is reserved for existing migration accounts' using errcode='22023';end if;
 insert into kf_admin_private.plans(business_id,mode) values(p_business,p_mode) on conflict(business_id) do update set mode=excluded.mode,updated_at=now();
 insert into kf_admin_private.plan_audit(business_id,actor,old_mode,new_mode) values(p_business,auth.uid(),coalesce(prev,'trial'),p_mode);
end $$;
create function kf_admin_private.pro_guard() returns trigger language plpgsql security definer set search_path='' as $$
declare bid uuid;
begin
 if tg_table_name='kf_job_finance' or tg_table_name='kf_portfolio_jobs' then select business_id into bid from public.kf_leads where id=new.lead_id;
 else bid:=new.business_id;
 if tg_op='UPDATE' then
 if not new.published and row(new.title,new.vehicle,new.service,new.description) is not distinct from row(old.title,old.vehicle,old.service,old.description) and (not new.permission_confirmed or new.permission_confirmed=old.permission_confirmed) then return new;end if;
 end if;
 end if;
 if not coalesce((kf_admin_private.plan_state(bid)->>'pro')::boolean,false) then raise exception 'Flow Pro required for this operation' using errcode='42501';end if;
 return new;
end $$;
create trigger kf_pro_finance before insert or update on public.kf_job_finance for each row execute function kf_admin_private.pro_guard();
create trigger kf_pro_portfolio before insert or update on public.kf_portfolios for each row execute function kf_admin_private.pro_guard();
create trigger kf_pro_portfolio_job before insert on public.kf_portfolio_jobs for each row execute function kf_admin_private.pro_guard();
create function kf_admin_private.portfolio_upload_allowed(p_name text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.kf_portfolios p join public.kf_businesses b on b.id=p.business_id where p.id::text=(storage.foldername(p_name))[1] and b.owner_id=auth.uid() and coalesce((kf_admin_private.plan_state(b.id)->>'pro')::boolean,false))
$$;
create policy kf_pro_portfolio_upload on storage.objects as restrictive for insert to authenticated with check(bucket_id<>'kf-portfolio' or kf_admin_private.portfolio_upload_allowed(name));
revoke all on function kf_admin_private.plan_state(uuid),kf_admin_private.plan_read(uuid),kf_admin_private.plan_write(uuid,text),kf_admin_private.pro_guard(),kf_admin_private.portfolio_upload_allowed(text) from public,anon,authenticated;
grant execute on function kf_admin_private.plan_read(uuid),kf_admin_private.plan_write(uuid,text),kf_admin_private.portfolio_upload_allowed(text) to authenticated;
create function public.kf_plan_read(p_business uuid) returns jsonb language sql stable security invoker set search_path='' as $$select kf_admin_private.plan_read(p_business)$$;
create function public.kf_plan_write(p_business uuid,p_mode text) returns void language sql security invoker set search_path='' as $$select kf_admin_private.plan_write(p_business,p_mode)$$;
revoke all on function public.kf_plan_read(uuid),public.kf_plan_write(uuid,text) from public,anon,authenticated;
grant execute on function public.kf_plan_read(uuid),public.kf_plan_write(uuid,text) to authenticated;
commit;
