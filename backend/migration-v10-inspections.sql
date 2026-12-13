begin;
create table public.kf_inspections (
 lead_id uuid primary key references public.kf_leads(id) on delete restrict,
 mileage integer check(mileage between 0 and 3000000),
 plate text not null default '' check(char_length(plate)<=20),
 damage jsonb not null default '{}'::jsonb check(jsonb_typeof(damage)='object' and octet_length(damage::text)<=10000 and damage - array['front','hood','roof','rear','trunk','left_front','left_rear','right_front','right_rear','glass','other'] = '{}'::jsonb),
 notes text not null default '' check(char_length(notes)<=2000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.kf_inspections enable row level security;
revoke all on public.kf_inspections from public,anon,authenticated;
grant select,delete on public.kf_inspections to authenticated;
grant insert(lead_id,mileage,plate,damage,notes),update(mileage,plate,damage,notes) on public.kf_inspections to authenticated;
create policy kf_inspect_select on public.kf_inspections for select to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_inspect_insert on public.kf_inspections for insert to authenticated with check(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_inspect_update on public.kf_inspections for update to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id)) with check(exists(select 1 from public.kf_leads l where l.id=lead_id));
create policy kf_inspect_delete on public.kf_inspections for delete to authenticated using(exists(select 1 from public.kf_leads l where l.id=lead_id));
create function public.kf_inspection_touch() returns trigger language plpgsql security invoker set search_path='' as $$begin new.updated_at=now();return new;end$$;
revoke execute on function public.kf_inspection_touch() from public,anon,authenticated;
create trigger kf_inspection_touch before update on public.kf_inspections for each row execute function public.kf_inspection_touch();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('kf-inspections','kf-inspections',false,2097152,array['image/jpeg']);
create policy kf_inspection_photo_select on storage.objects for select to authenticated using(bucket_id='kf-inspections' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy kf_inspection_photo_insert on storage.objects for insert to authenticated with check(bucket_id='kf-inspections' and (storage.foldername(name))[1]=(select auth.uid())::text and cardinality(storage.foldername(name))=2 and storage.filename(name) ~ '^(front|rear|left|right|detail1|detail2|detail3|detail4)\.jpg$' and exists(select 1 from public.kf_inspections i where i.lead_id::text=(storage.foldername(name))[2]));
create policy kf_inspection_photo_delete on storage.objects for delete to authenticated using(bucket_id='kf-inspections' and (storage.foldername(name))[1]=(select auth.uid())::text);
commit;
