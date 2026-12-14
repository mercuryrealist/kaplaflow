begin;
create table kf_admin_private.tickets(
 id uuid primary key default gen_random_uuid(),business_id uuid not null references public.kf_businesses(id) on delete cascade,
 subject text not null check(char_length(trim(subject)) between 3 and 120),
 category text not null check(category in ('technical','billing','feature','other')),
 status text not null default 'open' check(status in ('open','answered','closed')),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table kf_admin_private.ticket_messages(
 id bigint generated always as identity primary key,ticket_id uuid not null references kf_admin_private.tickets(id) on delete cascade,
 sender text not null check(sender in ('owner','admin')),body text not null check(char_length(trim(body)) between 3 and 2000),created_at timestamptz not null default now()
);
create table kf_admin_private.announcements(
 id uuid primary key default gen_random_uuid(),title text not null check(char_length(trim(title)) between 3 and 120),body text not null check(char_length(trim(body)) between 3 and 2000),
 kind text not null check(kind in ('update','maintenance','info')),published boolean not null default true,created_at timestamptz not null default now()
);
alter table kf_admin_private.tickets enable row level security;
alter table kf_admin_private.ticket_messages enable row level security;
alter table kf_admin_private.announcements enable row level security;
revoke all on kf_admin_private.tickets,kf_admin_private.ticket_messages,kf_admin_private.announcements from public,anon,authenticated;
revoke all on sequence kf_admin_private.ticket_messages_id_seq from public,anon,authenticated;
create index kf_tickets_business_recent on kf_admin_private.tickets(business_id,updated_at desc);
create index kf_ticket_messages_thread on kf_admin_private.ticket_messages(ticket_id,id);
CREATE OR REPLACE FUNCTION kf_admin_private.announcement_write(p_id uuid, p_title text, p_body text, p_kind text, p_published boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not kf_admin_private.is_admin() then raise exception 'Admin authorization required' using errcode='42501';end if;
 if p_id is null then
 if (select count(*) from kf_admin_private.announcements)>=30 then raise exception 'Announcement limit' using errcode='22023';end if;
 insert into kf_admin_private.announcements(title,body,kind,published) values(trim(p_title),trim(p_body),p_kind,p_published);
 else update kf_admin_private.announcements set published=p_published where id=p_id; if not found then raise exception 'Announcement not found' using errcode='22023';end if;
 end if;
end $function$;
CREATE OR REPLACE FUNCTION kf_admin_private.control_list(p_admin boolean, p_offset integer, p_filter text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 if auth.uid() is null or p_admin is null or (p_admin and not kf_admin_private.is_admin()) then raise exception 'Authorization required' using errcode='42501';end if;
 if p_filter is null or p_filter not in ('all','open','answered','closed') then raise exception 'Invalid filter' using errcode='22023';end if;
 with items as (select t.id,t.subject,t.category,t.status,t.created_at,t.updated_at,b.name as business_name from kf_admin_private.tickets t join public.kf_businesses b on b.id=t.business_id where (p_admin or b.owner_id=auth.uid()) and (p_filter='all' or t.status=p_filter))
 select jsonb_build_object('total',(select count(*) from items),'tickets',coalesce((select jsonb_agg(to_jsonb(x) order by x.updated_at desc,x.id) from (select * from items order by updated_at desc,id limit 20 offset greatest(0,least(coalesce(p_offset,0),100000)))x),'[]'::jsonb),
 'announcements',coalesce((select jsonb_agg(to_jsonb(a) order by a.created_at desc,a.id) from (select id,title,body,kind,published,created_at from kf_admin_private.announcements where p_admin or published order by created_at desc,id limit 30)a),'[]'::jsonb)) into result;
 return result;
end $function$;
CREATE OR REPLACE FUNCTION kf_admin_private.ticket_create(p_business uuid, p_subject text, p_category text, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare tid uuid;
begin
 if auth.uid() is null or not exists(select 1 from public.kf_businesses where id=p_business and owner_id=auth.uid()) then raise exception 'Authorization required' using errcode='42501';end if;
 perform 1 from public.kf_businesses where id=p_business for update;
 if (select count(*) from kf_admin_private.tickets where business_id=p_business and created_at>now()-interval '1 day')>=10 then raise exception 'Daily ticket limit' using errcode='22023';end if;
 insert into kf_admin_private.tickets(business_id,subject,category) values(p_business,trim(p_subject),p_category) returning id into tid;
 insert into kf_admin_private.ticket_messages(ticket_id,sender,body) values(tid,'owner',trim(p_body));return tid;
end $function$;
CREATE OR REPLACE FUNCTION kf_admin_private.ticket_reply(p_ticket uuid, p_admin boolean, p_body text, p_close boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t kf_admin_private.tickets%rowtype;
begin
 if auth.uid() is null or p_admin is null or p_close is null then raise exception 'Authorization required' using errcode='42501';end if;
 select * into t from kf_admin_private.tickets where id=p_ticket for update;
 if not found or not ((p_admin and kf_admin_private.is_admin()) or (not p_admin and exists(select 1 from public.kf_businesses where id=t.business_id and owner_id=auth.uid()))) then raise exception 'Authorization required' using errcode='42501';end if;
 if t.status='closed' then raise exception 'Ticket closed' using errcode='22023';end if;
 if p_close and not p_admin then raise exception 'Authorization required' using errcode='42501';end if;
 if (select count(*) from kf_admin_private.ticket_messages where ticket_id=p_ticket and created_at>now()-interval '1 day')>=100 then raise exception 'Daily message limit' using errcode='22023';end if;
 insert into kf_admin_private.ticket_messages(ticket_id,sender,body) values(p_ticket,case when p_admin then 'admin' else 'owner' end,trim(p_body));
 update kf_admin_private.tickets set status=case when p_close then 'closed' when p_admin then 'answered' else 'open' end,updated_at=now() where id=p_ticket;
end $function$;
CREATE OR REPLACE FUNCTION kf_admin_private.ticket_thread(p_ticket uuid, p_admin boolean, p_before bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or p_admin is null or not exists(select 1 from kf_admin_private.tickets t join public.kf_businesses b on b.id=t.business_id where t.id=p_ticket and ((p_admin and kf_admin_private.is_admin()) or (not p_admin and b.owner_id=auth.uid()))) then raise exception 'Authorization required' using errcode='42501';end if;
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.id) from (select id,sender,body,created_at from kf_admin_private.ticket_messages where ticket_id=p_ticket and (p_before is null or id<p_before) order by id desc limit 50)x),'[]'::jsonb);
end $function$;
CREATE OR REPLACE FUNCTION public.kf_announcement_write(p_id uuid, p_title text, p_body text, p_kind text, p_published boolean)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$select kf_admin_private.announcement_write(p_id,p_title,p_body,p_kind,p_published)$function$;
CREATE OR REPLACE FUNCTION public.kf_control_list(p_admin boolean DEFAULT false, p_offset integer DEFAULT 0, p_filter text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$select kf_admin_private.control_list(p_admin,p_offset,p_filter)$function$;
CREATE OR REPLACE FUNCTION public.kf_ticket_create(p_business uuid, p_subject text, p_category text, p_body text)
 RETURNS uuid
 LANGUAGE sql
 SET search_path TO ''
AS $function$select kf_admin_private.ticket_create(p_business,p_subject,p_category,p_body)$function$;
CREATE OR REPLACE FUNCTION public.kf_ticket_reply(p_ticket uuid, p_admin boolean, p_body text, p_close boolean DEFAULT false)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$select kf_admin_private.ticket_reply(p_ticket,p_admin,p_body,p_close)$function$;
CREATE OR REPLACE FUNCTION public.kf_ticket_thread(p_ticket uuid, p_admin boolean DEFAULT false, p_before bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$select kf_admin_private.ticket_thread(p_ticket,p_admin,p_before)$function$;
revoke all on function kf_admin_private.control_list(boolean,integer,text),kf_admin_private.ticket_create(uuid,text,text,text),kf_admin_private.ticket_thread(uuid,boolean,bigint),kf_admin_private.ticket_reply(uuid,boolean,text,boolean),kf_admin_private.announcement_write(uuid,text,text,text,boolean),public.kf_control_list(boolean,integer,text),public.kf_ticket_create(uuid,text,text,text),public.kf_ticket_thread(uuid,boolean,bigint),public.kf_ticket_reply(uuid,boolean,text,boolean),public.kf_announcement_write(uuid,text,text,text,boolean) from public,anon,authenticated;
grant execute on function kf_admin_private.control_list(boolean,integer,text),kf_admin_private.ticket_create(uuid,text,text,text),kf_admin_private.ticket_thread(uuid,boolean,bigint),kf_admin_private.ticket_reply(uuid,boolean,text,boolean),kf_admin_private.announcement_write(uuid,text,text,text,boolean),public.kf_control_list(boolean,integer,text),public.kf_ticket_create(uuid,text,text,text),public.kf_ticket_thread(uuid,boolean,bigint),public.kf_ticket_reply(uuid,boolean,text,boolean),public.kf_announcement_write(uuid,text,text,text,boolean) to authenticated;
commit;
