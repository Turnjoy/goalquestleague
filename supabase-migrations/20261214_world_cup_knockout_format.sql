-- Add knockout_format to world_cup_tournaments so the admin settings
-- (Single Leg vs Two Legs) persist instead of being discarded on save.

alter table public.world_cup_tournaments
  add column if not exists knockout_format text not null default 'single_match';

alter table public.world_cup_tournaments
  drop constraint if exists world_cup_tournaments_knockout_format_check;

alter table public.world_cup_tournaments
  add constraint world_cup_tournaments_knockout_format_check
  check (knockout_format in ('single_match', 'two_legged'));
