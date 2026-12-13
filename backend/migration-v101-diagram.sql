begin;
alter table public.kf_inspections drop constraint kf_inspections_damage_check;
alter table public.kf_inspections add constraint kf_inspections_damage_check check(jsonb_typeof(damage)='object' and octet_length(damage::text)<=48000 and damage - array['front','hood','roof','rear','trunk','windshield','rear_glass','left_fender','left_door_front','left_door_rear','left_quarter','left_mirror','left_sill','right_fender','right_door_front','right_door_rear','right_quarter','right_mirror','right_sill','left_headlamp','right_headlamp','left_tail','right_tail','other','left_front','left_rear','right_front','right_rear','glass'] = '{}'::jsonb);
commit;
