begin;
alter table public.kf_leads add column appointment_at timestamptz, add column delivery_at timestamptz, add column work_status text not null default 'waiting' check(work_status in ('waiting','scheduled','in_progress','ready','delivered'));
grant update(appointment_at,delivery_at,work_status) on public.kf_leads to authenticated;
create table public.kf_locations(
 business_id uuid primary key references public.kf_businesses(id) on delete cascade,
 address text not null check(char_length(address) between 5 and 300),
 lat double precision not null check(lat between -85 and 85),
 lon double precision not null check(lon between -180 and 180),
 listed boolean not null default false
);
alter table public.kf_locations enable row level security;
revoke all on public.kf_locations from public,anon,authenticated;
grant select on public.kf_locations to anon,authenticated;
grant insert(business_id,address,lat,lon,listed),update(address,lat,lon,listed),delete on public.kf_locations to authenticated;
create policy kf_loc_public on public.kf_locations for select to anon,authenticated using(listed and exists(select 1 from public.kf_businesses b where b.id=business_id and b.published));
create policy kf_loc_owner_read on public.kf_locations for select to authenticated using(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_loc_owner_insert on public.kf_locations for insert to authenticated with check(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_loc_owner_update on public.kf_locations for update to authenticated using(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid()))) with check(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create policy kf_loc_owner_delete on public.kf_locations for delete to authenticated using(exists(select 1 from public.kf_businesses b where b.id=business_id and b.owner_id=(select auth.uid())));
create table public.kf_review_invites(
 lead_id uuid primary key references public.kf_leads(id) on delete cascade,
 token_hash bytea unique not null, expires_at timestamptz not null, used boolean not null default false
);
alter table public.kf_review_invites enable row level security;
revoke all on public.kf_review_invites from public,anon,authenticated;
create table public.kf_reviews(
 id uuid primary key default gen_random_uuid(),
 lead_id uuid unique not null references public.kf_leads(id) on delete cascade,
 business_id uuid not null references public.kf_businesses(id) on delete cascade,
 display_name text not null check(char_length(display_name) between 2 and 40),
 rating smallint not null check(rating between 1 and 5),
 comment text not null check(char_length(comment) between 5 and 600),
 approved boolean not null default false, created_at timestamptz not null default now()
);
create index kf_reviews_business on public.kf_reviews(business_id);
alter table public.kf_reviews enable row level security;
revoke all on public.kf_reviews from public,anon,authenticated;
grant select(id,business_id,display_name,rating,comment,created_at) on public.kf_reviews to anon,authenticated;
create policy kf_review_public_read on public.kf_reviews for select to anon,authenticated using(approved and exists(select 1 from public.kf_locations l join public.kf_businesses b on b.id=l.business_id where l.business_id=kf_reviews.business_id and l.listed and b.published));
create function public.kf_issue_review(p_lead uuid) returns text language plpgsql security definer set search_path='' as $$
declare t text;
begin
 if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
 perform 1 from public.kf_leads l join public.kf_businesses b on b.id=l.business_id where l.id=p_lead and b.owner_id=(select auth.uid()) and l.status='won' and l.work_status='delivered' for update of l;
 if not found then raise exception 'Eligible delivery required'; end if;
 if exists(select 1 from public.kf_reviews where lead_id=p_lead) then raise exception 'Review already submitted'; end if;
 t:=gen_random_uuid()::text||gen_random_uuid()::text;
 insert into public.kf_review_invites(lead_id,token_hash,expires_at) values(p_lead,sha256(convert_to(t,'UTF8')),now()+interval '14 days')
 on conflict(lead_id) do update set token_hash=excluded.token_hash,expires_at=excluded.expires_at,used=false where not kf_review_invites.used;
 if not found then raise exception 'Invitation already used'; end if;
 return t;
end $$;
revoke all on function public.kf_issue_review(uuid) from public,anon,authenticated;
grant execute on function public.kf_issue_review(uuid) to authenticated;
create function public.kf_submit_review(p_token text,p_name text,p_rating integer,p_comment text) returns boolean language plpgsql security definer set search_path='' as $$
declare target uuid; biz uuid;
begin
 if p_token is null or length(p_token)<>72 or p_rating is null or p_rating not between 1 and 5 or p_name is null or length(trim(p_name)) not between 2 and 40 or p_comment is null or length(trim(p_comment)) not between 5 and 600 then raise exception 'Invalid review'; end if;
 select i.lead_id into target from public.kf_review_invites i where i.token_hash=sha256(convert_to(p_token,'UTF8')) and not i.used and i.expires_at>now();
 if not found then raise exception 'Invalid or expired invitation'; end if;
 select l.business_id into biz from public.kf_leads l where l.id=target and l.status='won' and l.work_status='delivered' for update;
 if not found then raise exception 'Invalid or expired invitation'; end if;
 update public.kf_review_invites set used=true where lead_id=target and token_hash=sha256(convert_to(p_token,'UTF8')) and not used and expires_at>now();
 if not found then raise exception 'Invalid or expired invitation'; end if;
 insert into public.kf_reviews(lead_id,business_id,display_name,rating,comment) values(target,biz,trim(p_name),p_rating,trim(p_comment));
 return true;
end $$;
revoke all on function public.kf_submit_review(text,text,integer,text) from public,anon,authenticated;
grant execute on function public.kf_submit_review(text,text,integer,text) to anon,authenticated;
commit;
