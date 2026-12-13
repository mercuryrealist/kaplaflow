-- KaplaFlow v0.3: reference schema only; already installed on KaplaFlow production. Execute only for a NEW project.
begin;
create table public.kf_businesses (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 name text not null check(char_length(name) between 2 and 100), slug text not null unique check(slug ~ '^[a-z0-9][a-z0-9-]{2,49}$'),
 phone text not null default '' check(char_length(phone)<=30), privacy_url text not null default '' check(char_length(privacy_url)<=500), published boolean not null default false,
 created_at timestamptz not null default now(), check(not published or (phone ~ '^[0-9+ ()-]{10,30}$' and privacy_url ~ '^https://'))
);
create index kf_business_owner on public.kf_businesses(owner_id);
create table public.kf_services (
 id uuid primary key default gen_random_uuid(), business_id uuid not null references public.kf_businesses on delete cascade,
 name text not null check(char_length(name) between 2 and 100), price integer not null check(price between 0 and 10000000), active boolean not null default true,
 unique(id,business_id)
);
create index kf_service_business on public.kf_services(business_id);
create table public.kf_leads (
 id uuid primary key default gen_random_uuid(), business_id uuid not null references public.kf_businesses on delete cascade, service_id uuid not null,
 customer_name text not null check(char_length(customer_name) between 2 and 100), phone text not null check(phone ~ '^[0-9+ ()-]{10,30}$'), vehicle text not null check(char_length(vehicle) between 2 and 100),
 vehicle_type text not null check(vehicle_type in ('standard','suv','large')), note text not null default '' check(char_length(note)<=500), notice_ack boolean not null check(notice_ack),
 service_name text not null, quote_low integer not null, quote_high integer not null,
 status text not null default 'new' check(status in ('new','contacted','quoted','won','lost')), final_amount integer check(final_amount between 0 and 20000000),
 created_at timestamptz not null default now(), foreign key(service_id,business_id) references public.kf_services(id,business_id) on delete restrict,
 check(status <> 'won' or final_amount is not null)
);
create index kf_leads_business_date on public.kf_leads(business_id,created_at desc);
create index kf_leads_service_business on public.kf_leads(service_id,business_id);
alter table public.kf_businesses enable row level security;
alter table public.kf_services enable row level security;
alter table public.kf_leads enable row level security;
revoke all on public.kf_businesses,public.kf_services,public.kf_leads from public,anon,authenticated;
grant select(id,name,slug,phone,privacy_url,published) on public.kf_businesses to anon,authenticated;
grant select(owner_id,created_at) on public.kf_businesses to authenticated;
grant insert(name,slug,phone,privacy_url,published),update(name,slug,phone,privacy_url,published) on public.kf_businesses to authenticated;
grant select on public.kf_services to anon,authenticated;
grant insert(business_id,name,price,active),update(name,price,active) on public.kf_services to authenticated;
grant insert(business_id,service_id,customer_name,phone,vehicle,vehicle_type,note,notice_ack) on public.kf_leads to anon,authenticated;
grant select,delete on public.kf_leads to authenticated;
grant update(status,final_amount) on public.kf_leads to authenticated;
create policy kf_business_public_read on public.kf_businesses for select to anon using(published);
create policy kf_business_owner_read on public.kf_businesses for select to authenticated using(published or owner_id=(select auth.uid()));
create policy kf_business_create on public.kf_businesses for insert to authenticated with check(owner_id=(select auth.uid()));
create policy kf_business_edit on public.kf_businesses for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
create policy kf_service_public_read on public.kf_services for select to anon using(active and exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.published));
create policy kf_service_owner_read on public.kf_services for select to authenticated using((active and exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.published)) or exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.owner_id=(select auth.uid())));
create policy kf_service_create on public.kf_services for insert to authenticated with check(exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.owner_id=(select auth.uid())));
create policy kf_service_edit on public.kf_services for update to authenticated using(exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.owner_id=(select auth.uid()))) with check(exists(select 1 from public.kf_businesses b where b.id=kf_services.business_id and b.owner_id=(select auth.uid())));
create policy kf_lead_public_create on public.kf_leads for insert to anon,authenticated with check(status='new' and final_amount is null and exists(select 1 from public.kf_services s join public.kf_businesses b on b.id=s.business_id where s.id=kf_leads.service_id and b.id=kf_leads.business_id and s.active and b.published));
create policy kf_lead_owner_read on public.kf_leads for select to authenticated using(exists(select 1 from public.kf_businesses b where b.id=kf_leads.business_id and b.owner_id=(select auth.uid())));
create policy kf_lead_owner_edit on public.kf_leads for update to authenticated using(exists(select 1 from public.kf_businesses b where b.id=kf_leads.business_id and b.owner_id=(select auth.uid()))) with check(exists(select 1 from public.kf_businesses b where b.id=kf_leads.business_id and b.owner_id=(select auth.uid())));
create policy kf_lead_owner_delete on public.kf_leads for delete to authenticated using(exists(select 1 from public.kf_businesses b where b.id=kf_leads.business_id and b.owner_id=(select auth.uid())));
create function public.kf_calculate_quote() returns trigger language plpgsql security invoker set search_path='' as $$
declare p integer; n text; multiplier numeric;
begin
 select s.price,s.name into p,n from public.kf_services s join public.kf_businesses b on b.id=s.business_id where s.id=new.service_id and s.business_id=new.business_id and s.active and b.published;
 if not found then raise exception 'Service unavailable'; end if;
 multiplier:=case new.vehicle_type when 'suv' then 1.2 when 'large' then 1.35 else 1 end;
 new.service_name:=n; new.quote_low:=round(p*multiplier/100)*100; new.quote_high:=round(new.quote_low*1.15/100)*100;
 return new;
end $$;
revoke execute on function public.kf_calculate_quote() from public,anon,authenticated;
create trigger kf_quote_before_insert before insert on public.kf_leads for each row execute function public.kf_calculate_quote();
commit;
