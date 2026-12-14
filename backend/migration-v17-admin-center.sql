begin;
create schema kf_admin_private;
revoke all on schema kf_admin_private from public,anon,authenticated;
grant usage on schema kf_admin_private to authenticated;
create table kf_admin_private.members(user_id uuid primary key references auth.users(id) on delete cascade,created_at timestamptz not null default now());
create table kf_admin_private.subscriptions(
 business_id uuid primary key references public.kf_businesses(id) on delete cascade,
 status text not null check(status in ('pilot','active','paused','ended')),
 ends_on date,
 monthly_fee numeric(10,2) not null default 0 check(monthly_fee between 0 and 1000000),
 updated_at timestamptz not null default now(),
 updated_by uuid references auth.users(id) on delete set null,
 check(status<>'pilot' or ends_on is not null),
 check(status<>'active' or monthly_fee>0)
);
create table kf_admin_private.audit(
 id bigint generated always as identity primary key,
 actor uuid references auth.users(id) on delete set null,
 business_id uuid,
 happened_at timestamptz not null default now(),
 old_state jsonb,new_state jsonb not null
);
alter table kf_admin_private.members enable row level security;
alter table kf_admin_private.subscriptions enable row level security;
alter table kf_admin_private.audit enable row level security;
revoke all on all tables in schema kf_admin_private from public,anon,authenticated;
revoke all on all sequences in schema kf_admin_private from public,anon,authenticated;
create function kf_admin_private.is_admin() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from kf_admin_private.members where user_id=auth.uid())
$$;
create function kf_admin_private.dashboard(p_search text,p_status text,p_offset integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; term text:=lower(left(trim(coalesce(p_search,'')),100)); off integer:=greatest(0,least(coalesce(p_offset,0),100000));
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_status is null or p_status not in ('all','unassigned','pilot','active','paused','ended') then raise exception 'Invalid status' using errcode='22023';end if;
 select jsonb_build_object(
 'summary',jsonb_build_object(
 'accounts',(select count(*) from auth.users),
 'businesses',(select count(*) from public.kf_businesses),
 'published',(select count(*) from public.kf_businesses where published),
 'active_30d',(select count(distinct business_id) from public.kf_leads where created_at>=now()-interval '30 days'),
 'leads_30d',(select count(*) from public.kf_leads where created_at>=now()-interval '30 days'),
 'web_30d',(select count(*) from public.kf_leads where created_at>=now()-interval '30 days' and intake_source='web'),
 'inspections',(select count(*) from public.kf_inspections),
 'finance_jobs',(select count(distinct lead_id) from public.kf_job_finance),
 'portfolios',(select count(*) from public.kf_portfolios),
 'pilot',(select count(*) from kf_admin_private.subscriptions where status='pilot' and ends_on>=(now() at time zone 'Europe/Istanbul')::date),
 'active',(select count(*) from kf_admin_private.subscriptions where status='active' and (ends_on is null or ends_on>=(now() at time zone 'Europe/Istanbul')::date)),
 'monthly_planned',(select coalesce(sum(monthly_fee),0) from kf_admin_private.subscriptions where status='active' and (ends_on is null or ends_on>=(now() at time zone 'Europe/Istanbul')::date)),
 'expired',(select count(*) from kf_admin_private.subscriptions where status in ('pilot','active') and ends_on<(now() at time zone 'Europe/Istanbul')::date)
 ),
 'total',(select count(*) from public.kf_businesses b left join kf_admin_private.subscriptions s on s.business_id=b.id where (term='' or strpos(lower(b.name),term)>0 or strpos(lower(b.slug),term)>0) and (p_status='all' or coalesce(s.status,'unassigned')=p_status)),
 'rows',coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at desc,t.id) from (
 select b.id,b.name,b.slug,b.published,b.created_at,coalesce(s.status,'unassigned') as status,s.ends_on,coalesce(s.monthly_fee,0) as monthly_fee,
 (select count(*) from public.kf_leads l where l.business_id=b.id) as leads,
 (select count(*) from public.kf_leads l where l.business_id=b.id and l.created_at>=now()-interval '30 days') as leads_30d,
 (select max(l.created_at) from public.kf_leads l where l.business_id=b.id) as last_lead,
 (select count(*) from public.kf_services v where v.business_id=b.id and v.active) as services,
 (select count(*) from public.kf_portfolios v where v.business_id=b.id and v.published) as published_portfolios,
 (s.ends_on is not null and s.ends_on<(now() at time zone 'Europe/Istanbul')::date and s.status in ('pilot','active')) as expired
 from public.kf_businesses b left join kf_admin_private.subscriptions s on s.business_id=b.id
 where (term='' or strpos(lower(b.name),term)>0 or strpos(lower(b.slug),term)>0) and (p_status='all' or coalesce(s.status,'unassigned')=p_status)
 order by b.created_at desc,b.id limit 25 offset off
 ) t),'[]'::jsonb),
 'audit',coalesce((select jsonb_agg(to_jsonb(a) order by a.happened_at desc,a.id desc) from (
 select x.id,x.happened_at,b.name as business_name,x.old_state,x.new_state from kf_admin_private.audit x left join public.kf_businesses b on b.id=x.business_id order by x.happened_at desc,x.id desc limit 20
 ) a),'[]'::jsonb)
 ) into result;
 return result;
end $$;
create function kf_admin_private.set_subscription(p_business uuid,p_status text,p_ends date,p_fee numeric) returns void language plpgsql security definer set search_path='' as $$
declare prev jsonb;
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_status is null or p_status not in ('pilot','active','paused','ended') or p_fee is null or p_fee<0 or p_fee>1000000 or p_fee<>round(p_fee,2) or (p_status='pilot' and (p_ends is null or p_fee<>0)) or (p_status='active' and p_fee<=0) then raise exception 'Invalid subscription' using errcode='22023';end if;
 perform 1 from public.kf_businesses where id=p_business for update;
 if not found then raise exception 'Business not found' using errcode='22023';end if;
 select jsonb_build_object('status',status,'ends_on',ends_on,'monthly_fee',monthly_fee) into prev from kf_admin_private.subscriptions where business_id=p_business;
 insert into kf_admin_private.subscriptions(business_id,status,ends_on,monthly_fee,updated_by) values(p_business,p_status,p_ends,p_fee,auth.uid())
 on conflict(business_id) do update set status=excluded.status,ends_on=excluded.ends_on,monthly_fee=excluded.monthly_fee,updated_by=excluded.updated_by,updated_at=now();
 insert into kf_admin_private.audit(actor,business_id,old_state,new_state) values(auth.uid(),p_business,prev,jsonb_build_object('status',p_status,'ends_on',p_ends,'monthly_fee',p_fee));
end $$;
revoke all on all functions in schema kf_admin_private from public,anon,authenticated;
grant execute on function kf_admin_private.is_admin(),kf_admin_private.dashboard(text,text,integer),kf_admin_private.set_subscription(uuid,text,date,numeric) to authenticated;
create function public.kf_admin_access() returns boolean language sql stable security invoker set search_path='' as $$select kf_admin_private.is_admin()$$;
create function public.kf_admin_dashboard(p_search text default '',p_status text default 'all',p_offset integer default 0) returns jsonb language sql stable security invoker set search_path='' as $$select kf_admin_private.dashboard(p_search,p_status,p_offset)$$;
create function public.kf_admin_set_subscription(p_business uuid,p_status text,p_ends date,p_fee numeric) returns void language sql security invoker set search_path='' as $$select kf_admin_private.set_subscription(p_business,p_status,p_ends,p_fee)$$;
revoke all on function public.kf_admin_access(),public.kf_admin_dashboard(text,text,integer),public.kf_admin_set_subscription(uuid,text,date,numeric) from public,anon,authenticated;
grant execute on function public.kf_admin_access(),public.kf_admin_dashboard(text,text,integer),public.kf_admin_set_subscription(uuid,text,date,numeric) to authenticated;
commit;
