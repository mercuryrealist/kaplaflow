begin;
alter table public.kf_leads add column recover_stage_at timestamptz, add column recover_plan_set boolean not null default false;
grant update(recover_plan_set) on public.kf_leads to authenticated;
create table public.kf_recover_events(
 id uuid primary key default gen_random_uuid(),
 lead_id uuid not null references public.kf_leads(id) on delete cascade,
 happened_at timestamptz not null default now(),
 outcome text not null check(outcome in ('no_answer','interested','thinking','later','declined','appointment')),
 note text not null default '' check(char_length(note)<=1000),
 next_at timestamptz
);
create index kf_recover_events_lead_time on public.kf_recover_events(lead_id,happened_at desc,id);
alter table public.kf_recover_events enable row level security;
revoke all on public.kf_recover_events from public,anon,authenticated;
grant select on public.kf_recover_events to authenticated;
grant insert(lead_id,outcome,note,next_at) on public.kf_recover_events to authenticated;
create policy kf_recover_events_read on public.kf_recover_events for select to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_recover_events_insert on public.kf_recover_events for insert to authenticated with check(exists(select 1 from public.kf_leads l where l.id=lead_id));
create function public.kf_recover_stage_touch() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if tg_op='INSERT' then new.recover_stage_at=now();
 elsif new.status is distinct from old.status then new.recover_stage_at=now();
 end if;
 if tg_op='UPDATE' and new.recover_last_at is distinct from old.recover_last_at and new.recover_last_at is not null then new.recover_last_at=clock_timestamp();end if;
 return new;
end $$;
revoke execute on function public.kf_recover_stage_touch() from public,anon,authenticated;
create trigger kf_recover_stage_touch before insert or update on public.kf_leads for each row execute function public.kf_recover_stage_touch();
create function public.kf_recover_event_append() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if new.recover_last_at is distinct from old.recover_last_at and new.recover_last_at is not null and new.recover_outcome<>'' then
 insert into public.kf_recover_events(lead_id,outcome,note,next_at) values(new.id,new.recover_outcome,new.recover_note,new.recover_next_at);
 end if;
 return new;
end $$;
revoke execute on function public.kf_recover_event_append() from public,anon,authenticated;
create trigger kf_recover_event_append after update on public.kf_leads for each row execute function public.kf_recover_event_append();
create table public.kf_job_finance(
 lead_id uuid not null references public.kf_leads(id) on delete restrict,
 stage text not null check(stage in ('plan','actual')),
 revenue numeric(14,2) not null check(revenue between 0 and 20000000),
 film_meters numeric(10,2) not null default 0 check(film_meters between 0 and 10000),
 film_unit numeric(12,2) not null default 0 check(film_unit between 0 and 200000),
 labor numeric(14,2) not null default 0 check(labor between 0 and 20000000),
 supplies numeric(14,2) not null default 0 check(supplies between 0 and 20000000),
 outsourced numeric(14,2) not null default 0 check(outsourced between 0 and 20000000),
 overhead numeric(14,2) not null default 0 check(overhead between 0 and 20000000),
 payment_fees numeric(14,2) not null default 0 check(payment_fees between 0 and 20000000),
 other numeric(14,2) not null default 0 check(other between 0 and 20000000),
 target_margin numeric(5,2) not null default 25 check(target_margin between 0 and 90),
 note text not null default '' check(char_length(note)<=1000),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 primary key(lead_id,stage)
);
alter table public.kf_job_finance enable row level security;
revoke all on public.kf_job_finance from public,anon,authenticated;
grant select,delete on public.kf_job_finance to authenticated;
grant insert(lead_id,stage,revenue,film_meters,film_unit,labor,supplies,outsourced,overhead,payment_fees,other,target_margin,note),update(revenue,film_meters,film_unit,labor,supplies,outsourced,overhead,payment_fees,other,target_margin,note) on public.kf_job_finance to authenticated;
create policy kf_finance_read on public.kf_job_finance for select to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_finance_insert on public.kf_job_finance for insert to authenticated with check(exists(select 1 from public.kf_leads l where l.id=lead_id and (stage='plan' or l.status='won')));
create policy kf_finance_update on public.kf_job_finance for update to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id)) with check(exists(select 1 from public.kf_leads l where l.id=lead_id and (stage='plan' or l.status='won')));
create policy kf_finance_delete on public.kf_job_finance for delete to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create function public.kf_finance_touch() returns trigger language plpgsql security invoker set search_path='' as $$begin new.updated_at=now();return new;end$$;
revoke execute on function public.kf_finance_touch() from public,anon,authenticated;
create trigger kf_finance_touch before update on public.kf_job_finance for each row execute function public.kf_finance_touch();
commit;
