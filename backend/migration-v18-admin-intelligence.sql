begin;
create table kf_admin_private.review_actions(
 id bigint generated always as identity primary key,
 review_id uuid not null references public.kf_reviews(id) on delete cascade,
 actor uuid references auth.users(id) on delete set null,
 happened_at timestamptz not null default now(),
 decision text not null check(decision in ('approve','hide')),
 reason text not null check(char_length(trim(reason)) between 3 and 300)
);
alter table kf_admin_private.review_actions enable row level security;
revoke all on kf_admin_private.review_actions from public,anon,authenticated;
revoke all on sequence kf_admin_private.review_actions_id_seq from public,anon,authenticated;
create index kf_admin_review_actions_recent on kf_admin_private.review_actions(review_id,id desc);
create function kf_admin_private.intelligence() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare today date:=(now() at time zone 'Europe/Istanbul')::date;
declare result jsonb;
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 with days as (select today-i as day from generate_series(0,29) i),
 a as (select (created_at at time zone 'Europe/Istanbul')::date as day,count(*) as n from auth.users where created_at>=((today-29)::timestamp at time zone 'Europe/Istanbul') group by 1),
 b as (select (created_at at time zone 'Europe/Istanbul')::date as day,count(*) as n from public.kf_businesses where created_at>=((today-29)::timestamp at time zone 'Europe/Istanbul') group by 1),
 l as (select (created_at at time zone 'Europe/Istanbul')::date as day,count(*) as n,count(*) filter(where intake_source='web') as web from public.kf_leads where created_at>=((today-29)::timestamp at time zone 'Europe/Istanbul') group by 1)
 select jsonb_build_object(
 'as_of',now(),
 'daily',(select jsonb_agg(jsonb_build_object('day',d.day,'accounts',coalesce(a.n,0),'businesses',coalesce(b.n,0),'leads',coalesce(l.n,0),'web',coalesce(l.web,0)) order by d.day) from days d left join a using(day) left join b using(day) left join l using(day)),
 'expired_count',(select count(*) from kf_admin_private.subscriptions where status in ('pilot','active') and ends_on<today),
 'soon_count',(select count(*) from kf_admin_private.subscriptions where status in ('pilot','active') and ends_on between today and today+7),
 'expiries',coalesce((select jsonb_agg(to_jsonb(t) order by t.ends_on,t.id) from (select b.id,b.name,b.slug,s.status,s.ends_on,s.ends_on-today as days_left from kf_admin_private.subscriptions s join public.kf_businesses b on b.id=s.business_id where s.status in ('pilot','active') and s.ends_on<=today+7 order by s.ends_on,b.id limit 20) t),'[]'::jsonb),
 'storage',coalesce((select jsonb_agg(to_jsonb(t) order by t.bucket_id) from (select bucket_id,count(*) as objects,coalesce(sum(case when metadata->>'size' ~ '^[0-9]{1,15}$' then (metadata->>'size')::numeric else 0 end),0) as known_bytes,count(*) filter(where coalesce(metadata->>'size','') !~ '^[0-9]{1,15}$') as unknown_size from storage.objects where bucket_id in ('kf-inspections','kf-portfolio') group by bucket_id)t),'[]'::jsonb),
 'pending_reviews',(select count(*) from public.kf_reviews r where not r.approved and not exists(select 1 from kf_admin_private.review_actions x where x.review_id=r.id))
 ) into result;
 return result;
end $$;
create function kf_admin_private.reviews(p_state text,p_offset integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_state is null or p_state not in ('pending','approved','hidden','all') then raise exception 'Invalid filter' using errcode='22023';end if;
 with items as (
 select r.id,b.name as business_name,r.rating,r.comment,r.created_at,
 case when r.approved then 'approved' when x.decision is not null then 'hidden' else 'pending' end as state,x.reason,x.happened_at as moderated_at
 from public.kf_reviews r join public.kf_businesses b on b.id=r.business_id
 left join lateral (select decision,reason,happened_at from kf_admin_private.review_actions where review_id=r.id order by id desc limit 1) x on true
 ), filtered as (select * from items where p_state='all' or state=p_state)
 select jsonb_build_object('total',(select count(*) from filtered),'rows',coalesce((select jsonb_agg(to_jsonb(t) order by t.created_at desc,t.id) from (select * from filtered order by created_at desc,id limit 20 offset greatest(0,least(coalesce(p_offset,0),100000)))t),'[]'::jsonb)) into result;
 return result;
end $$;
create function kf_admin_private.moderate_review(p_review uuid,p_decision text,p_reason text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_decision is null or p_decision not in ('approve','hide') or p_reason is null or char_length(trim(p_reason)) not between 3 and 300 then raise exception 'Decision and reason required' using errcode='22023';end if;
 perform 1 from public.kf_reviews where id=p_review for update;
 if not found then raise exception 'Review not found' using errcode='22023';end if;
 update public.kf_reviews set approved=(p_decision='approve') where id=p_review;
 insert into kf_admin_private.review_actions(review_id,actor,decision,reason) values(p_review,auth.uid(),p_decision,trim(p_reason));
end $$;
revoke all on function kf_admin_private.intelligence(),kf_admin_private.reviews(text,integer),kf_admin_private.moderate_review(uuid,text,text) from public,anon,authenticated;
grant execute on function kf_admin_private.intelligence(),kf_admin_private.reviews(text,integer),kf_admin_private.moderate_review(uuid,text,text) to authenticated;
create function public.kf_admin_intelligence() returns jsonb language sql stable security invoker set search_path='' as $$select kf_admin_private.intelligence()$$;
create function public.kf_admin_reviews(p_state text default 'pending',p_offset integer default 0) returns jsonb language sql stable security invoker set search_path='' as $$select kf_admin_private.reviews(p_state,p_offset)$$;
create function public.kf_admin_moderate_review(p_review uuid,p_decision text,p_reason text) returns void language sql security invoker set search_path='' as $$select kf_admin_private.moderate_review(p_review,p_decision,p_reason)$$;
revoke all on function public.kf_admin_intelligence(),public.kf_admin_reviews(text,integer),public.kf_admin_moderate_review(uuid,text,text) from public,anon,authenticated;
grant execute on function public.kf_admin_intelligence(),public.kf_admin_reviews(text,integer),public.kf_admin_moderate_review(uuid,text,text) to authenticated;
commit;
