begin;
drop policy kf_inspection_photo_insert on storage.objects;
create policy kf_inspection_photo_insert on storage.objects for insert to authenticated with check(
 bucket_id='kf-inspections' and (storage.foldername(name))[1]=(select auth.uid())::text
 and cardinality(storage.foldername(name))=2
 and storage.filename(name) in ('front.jpg','rear.jpg','left.jpg','right.jpg','detail1.jpg','detail2.jpg','detail3.jpg','detail4.jpg')
 and exists(select 1 from public.kf_inspections i where i.lead_id::text=(storage.foldername(objects.name))[2])
);
create index if not exists kf_leads_business_created_id on public.kf_leads(business_id,created_at desc,id);
create function public.kf_portfolio_hide_on_business_change() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if old.published and not new.published then
 update public.kf_portfolios p set published=false where p.business_id=new.id and p.published;
 end if;
 return new;
end $$;
revoke execute on function public.kf_portfolio_hide_on_business_change() from public,anon,authenticated;
create trigger kf_portfolio_hide_on_business_change after update of published on public.kf_businesses for each row execute function public.kf_portfolio_hide_on_business_change();
commit;
