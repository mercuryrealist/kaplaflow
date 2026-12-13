begin;
create table public.kf_portfolios(
 id uuid primary key default gen_random_uuid(),
 business_id uuid not null references public.kf_businesses(id) on delete restrict,
 title text not null check(char_length(trim(title)) between 3 and 100),
 vehicle text not null check(char_length(trim(vehicle)) between 2 and 100),
 service text not null check(char_length(trim(service)) between 2 and 100),
 description text not null default '' check(char_length(description)<=1000),
 permission_confirmed boolean not null default false,
 published boolean not null default false,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 published_at timestamptz,
 check(not published or (permission_confirmed and published_at is not null))
);
create index kf_portfolios_business on public.kf_portfolios(business_id,created_at desc);
alter table public.kf_portfolios enable row level security;
revoke all on public.kf_portfolios from public,anon,authenticated;
grant select on public.kf_portfolios to anon,authenticated;
grant insert(business_id,title,vehicle,service,description),update(title,vehicle,service,description,permission_confirmed,published),delete on public.kf_portfolios to authenticated;
create policy kf_portfolio_public on public.kf_portfolios for select to anon,authenticated using(published and exists(select 1 from public.kf_businesses b where b.id=business_id and b.published));
create policy kf_portfolio_owner_read on public.kf_portfolios for select to authenticated using(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_portfolio_owner_insert on public.kf_portfolios for insert to authenticated with check(not published and exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_portfolio_owner_update on public.kf_portfolios for update to authenticated using(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid()))) with check(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_portfolio_owner_delete on public.kf_portfolios for delete to authenticated using(not published and exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create table public.kf_portfolio_jobs(
 portfolio_id uuid primary key references public.kf_portfolios(id) on delete cascade,
 lead_id uuid not null unique references public.kf_leads(id) on delete restrict
);
alter table public.kf_portfolio_jobs enable row level security;
revoke all on public.kf_portfolio_jobs from public,anon,authenticated;
grant select,insert(portfolio_id,lead_id) on public.kf_portfolio_jobs to authenticated;
create policy kf_portfolio_job_read on public.kf_portfolio_jobs for select to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_portfolio_job_create on public.kf_portfolio_jobs for insert to authenticated with check(exists(select 1 from public.kf_leads l join public.kf_portfolios p on p.business_id=l.business_id where l.id=lead_id and p.id=portfolio_id and l.status='won' and l.work_status='delivered' and not p.published));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('kf-portfolio','kf-portfolio',false,2097152,array['image/jpeg']);
create policy kf_portfolio_image_public on storage.objects for select to anon,authenticated using(bucket_id='kf-portfolio' and cardinality(storage.foldername(name))=1 and storage.filename(name) in ('before.jpg','after.jpg','detail1.jpg','detail2.jpg') and exists(select 1 from public.kf_portfolios p join public.kf_businesses b on b.id=p.business_id where p.id::text=(storage.foldername(objects.name))[1] and p.published and b.published));
create policy kf_portfolio_image_owner_read on storage.objects for select to authenticated using(bucket_id='kf-portfolio' and exists(select 1 from public.kf_portfolios p join public.kf_businesses b on b.id=p.business_id where p.id::text=(storage.foldername(objects.name))[1] and b.owner_id=(select auth.uid())));
create policy kf_portfolio_image_owner_add on storage.objects for insert to authenticated with check(bucket_id='kf-portfolio' and cardinality(storage.foldername(name))=1 and storage.filename(name) in ('before.jpg','after.jpg','detail1.jpg','detail2.jpg') and exists(select 1 from public.kf_portfolios p join public.kf_businesses b on b.id=p.business_id where p.id::text=(storage.foldername(objects.name))[1] and not p.published and b.owner_id=(select auth.uid())));
create policy kf_portfolio_image_owner_remove on storage.objects for delete to authenticated using(bucket_id='kf-portfolio' and exists(select 1 from public.kf_portfolios p join public.kf_businesses b on b.id=p.business_id where p.id::text=(storage.foldername(objects.name))[1] and not p.published and b.owner_id=(select auth.uid())));
create function public.kf_create_portfolio(p_lead uuid,p_title text,p_vehicle text,p_service text,p_description text) returns uuid language plpgsql security invoker set search_path='' as $$
declare biz uuid; target uuid;
begin
 select l.business_id into biz from public.kf_leads l where l.id=p_lead and l.status='won' and l.work_status='delivered';
 if not found then raise exception 'Eligible delivered job required';end if;
 insert into public.kf_portfolios(business_id,title,vehicle,service,description) values(biz,trim(p_title),trim(p_vehicle),trim(p_service),trim(p_description)) returning id into target;
 insert into public.kf_portfolio_jobs(portfolio_id,lead_id) values(target,p_lead);
 return target;
end $$;
revoke all on function public.kf_create_portfolio(uuid,text,text,text,text) from public,anon,authenticated;
grant execute on function public.kf_create_portfolio(uuid,text,text,text,text) to authenticated;
create function public.kf_portfolio_guard() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if tg_op='DELETE' then
 if exists(select 1 from storage.objects o where o.bucket_id='kf-portfolio' and (storage.foldername(o.name))[1]=old.id::text) then raise exception 'Remove portfolio images first';end if;
 return old;
 end if;
 if new.published then
 if old.published and row(new.title,new.vehicle,new.service,new.description) is distinct from row(old.title,old.vehicle,old.service,old.description) then raise exception 'Unpublish before editing';end if;
 if not new.permission_confirmed or not exists(select 1 from public.kf_businesses b where b.id=new.business_id and b.published) or not exists(select 1 from public.kf_portfolio_jobs j join public.kf_leads l on l.id=j.lead_id where j.portfolio_id=new.id and l.business_id=new.business_id and l.status='won' and l.work_status='delivered') then raise exception 'Permission, public business and delivered job required';end if;
 if (select count(*) from storage.objects o where o.bucket_id='kf-portfolio' and o.name in (new.id::text||'/before.jpg',new.id::text||'/after.jpg'))<>2 then raise exception 'Before and after photos required';end if;
 if not old.published then new.published_at=now();end if;
 else new.published_at=null;
 end if;
 new.updated_at=now();return new;
end $$;
revoke execute on function public.kf_portfolio_guard() from public,anon,authenticated;
create trigger kf_portfolio_guard before update or delete on public.kf_portfolios for each row execute function public.kf_portfolio_guard();
create function public.kf_portfolio_hide_on_job_change() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if new.status<>'won' or new.work_status<>'delivered' then
 update public.kf_portfolios p set published=false where p.published and p.id in(select j.portfolio_id from public.kf_portfolio_jobs j where j.lead_id=new.id);
 end if;
 return new;
end $$;
revoke execute on function public.kf_portfolio_hide_on_job_change() from public,anon,authenticated;
create trigger kf_portfolio_hide_on_job_change after update of status,work_status on public.kf_leads for each row execute function public.kf_portfolio_hide_on_job_change();
commit;
