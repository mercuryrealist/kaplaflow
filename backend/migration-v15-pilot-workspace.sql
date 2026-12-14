begin;
alter table public.kf_businesses
 add column brand_accent text not null default 'champagne' check(brand_accent in ('champagne','silver','ocean','forest')),
 add column brand_tagline text not null default '' check(char_length(brand_tagline)<=90),
 add column brand_intro text not null default '' check(char_length(brand_intro)<=500);
grant select(brand_accent,brand_tagline,brand_intro) on public.kf_businesses to anon,authenticated;
grant update(brand_accent,brand_tagline,brand_intro) on public.kf_businesses to authenticated;
alter table public.kf_leads add column intake_source text not null default 'web' check(intake_source in ('web','phone','whatsapp','walkin','other'));
-- Retire the old dormant public INSERT policy before granting owner-only manual INSERT.
drop policy kf_lead_public_create on public.kf_leads;
grant insert(business_id,service_id,customer_name,phone,vehicle,vehicle_type,note,notice_ack,intake_source) on public.kf_leads to authenticated;
create policy kf_lead_owner_manual_create on public.kf_leads for insert to authenticated with check(
 intake_source in ('phone','whatsapp','walkin','other') and status='new' and final_amount is null and notice_ack
 and exists(select 1 from public.kf_businesses b join public.kf_services s on s.business_id=b.id
 where b.id=kf_leads.business_id and b.owner_id=(select auth.uid()) and s.id=kf_leads.service_id and s.active)
);
create or replace function public.kf_calculate_quote() returns trigger language plpgsql security invoker set search_path='' as $$
declare p integer; n text; multiplier numeric;
begin
 select s.price,s.name into p,n from public.kf_services s join public.kf_businesses b on b.id=s.business_id
 where s.id=new.service_id and s.business_id=new.business_id and s.active
 and ((new.intake_source='web' and b.published) or (new.intake_source<>'web' and b.owner_id=(select auth.uid())));
 if not found then raise exception 'Service unavailable'; end if;
 multiplier:=case new.vehicle_type when 'suv' then 1.2 when 'large' then 1.35 else 1 end;
 new.service_name:=n; new.quote_low:=round(p*multiplier/100)*100; new.quote_high:=round(new.quote_low*1.15/100)*100;
 return new;
end $$;
commit;
