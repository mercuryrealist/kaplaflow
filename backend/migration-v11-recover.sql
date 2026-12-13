begin;
alter table public.kf_leads
 add column recover_next_at timestamptz,
 add column recover_last_at timestamptz,
 add column recover_outcome text not null default '' check(recover_outcome in ('','no_answer','interested','thinking','later','declined','appointment')),
 add column recover_note text not null default '' check(char_length(recover_note)<=1000),
 add column recover_blocked boolean not null default false,
 add constraint kf_recover_blocked_no_due check(not recover_blocked or recover_next_at is null);
grant update(recover_next_at,recover_last_at,recover_outcome,recover_note,recover_blocked) on public.kf_leads to authenticated;
commit;
