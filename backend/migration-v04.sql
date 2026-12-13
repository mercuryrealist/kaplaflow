-- Reference only: already applied to production. Run only after schema-v03.sql on a fresh project.
create schema if not exists kf_private;
revoke all on schema kf_private from public,anon,authenticated;
grant usage on schema kf_private to service_role;
create table kf_private.quote_rate (
 business_id uuid not null, bucket timestamptz not null, subject text not null, hits integer not null check(hits>0),
 primary key(business_id,bucket,subject)
);
create index kf_quote_rate_bucket on kf_private.quote_rate(bucket);
alter table kf_private.quote_rate enable row level security;
revoke all on kf_private.quote_rate from public,anon,authenticated;
grant select,insert,update,delete on kf_private.quote_rate to service_role;
revoke insert(business_id,service_id,customer_name,phone,vehicle,vehicle_type,note,notice_ack) on public.kf_leads from anon,authenticated;
revoke insert on public.kf_leads from anon,authenticated;
grant select on public.kf_businesses,public.kf_services to service_role;
grant insert on public.kf_leads to service_role;
create function public.kf_submit_verified_quote(p_business uuid,p_service uuid,p_name text,p_phone text,p_vehicle text,p_type text,p_note text,p_subject text)
returns void language plpgsql security invoker set search_path='' as $$
declare slot timestamptz:=date_bin('15 minutes',now(),'2026-01-01 00:00:00+00'::timestamptz); n integer;
begin
 if p_subject is null or p_subject !~ '^[0-9a-f]{64}$' then raise exception 'INVALID_SUBJECT'; end if;
 delete from kf_private.quote_rate where bucket < now()-interval '24 hours';
 insert into kf_private.quote_rate as r values(p_business,slot,'all',1)
 on conflict(business_id,bucket,subject) do update set hits=r.hits+1 where r.hits<30 returning hits into n;
 if n is null then raise exception 'RATE_LIMIT'; end if;
 insert into kf_private.quote_rate as r values(p_business,slot,p_subject,1)
 on conflict(business_id,bucket,subject) do update set hits=r.hits+1 where r.hits<3 returning hits into n;
 if n is null then raise exception 'RATE_LIMIT'; end if;
 insert into public.kf_leads(business_id,service_id,customer_name,phone,vehicle,vehicle_type,note,notice_ack)
 values(p_business,p_service,p_name,p_phone,p_vehicle,p_type,coalesce(p_note,''),true);
end $$;
revoke execute on function public.kf_submit_verified_quote(uuid,uuid,text,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.kf_submit_verified_quote(uuid,uuid,text,text,text,text,text,text) to service_role;
