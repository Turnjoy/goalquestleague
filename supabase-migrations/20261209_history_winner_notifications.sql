-- Send private congratulations when a league or cup winner is archived.
-- Cup winners are recorded once per cup configuration through the admin RPC.

alter table public.notifications
  drop constraint if exists notifications_event_type_check;
alter table public.notifications
  add constraint notifications_event_type_check
  check (event_type in (
    'club_manager_changed',
    'season_fixtures_available',
    'competition_winner_congratulations',
    'world_cup_started'
  ));

alter table public.trophy_tiers
  add column if not exists sort_order integer;

with ordered_tiers as (
  select id, row_number() over (order by trophy_slug)::integer as next_sort_order
  from public.trophy_tiers
)
update public.trophy_tiers tier
set sort_order = ordered_tiers.next_sort_order
from ordered_tiers
where tier.id = ordered_tiers.id
  and tier.sort_order is null;

alter table public.trophy_tiers
  alter column sort_order set not null;
create unique index if not exists trophy_tiers_sort_order_uidx
  on public.trophy_tiers (sort_order);

alter table public.season_histories
  add column if not exists winner_manager_name text,
  add column if not exists winner_club_name text;

-- Cup records snapshot the historical winner so public history is stable when
-- a club manager or club display name changes in a later season.
create table if not exists public.cup_histories (
  id uuid primary key default gen_random_uuid(),
  cup_config_id uuid not null unique references public.cup_configurations(id) on delete restrict,
  season integer not null,
  cup_name text not null,
  winner_club_id uuid not null references public.league_clubs(id) on delete restrict,
  winner_club_name text not null,
  winner_manager_id uuid references public.profiles(id) on delete set null,
  winner_manager_name text,
  created_at timestamptz not null default now()
);

create index if not exists cup_histories_season_idx
  on public.cup_histories (season desc, cup_name);

alter table public.cup_histories enable row level security;
drop policy if exists cup_histories_public_read on public.cup_histories;
create policy cup_histories_public_read on public.cup_histories
  for select to anon, authenticated using (true);
drop policy if exists cup_histories_admin_write on public.cup_histories;
create policy cup_histories_admin_write on public.cup_histories
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select on public.cup_histories to anon, authenticated;
grant insert, update, delete on public.cup_histories to authenticated;

create or replace function public.notify_league_history_winner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  league_value text;
  division_value text;
  winner_name_value text;
begin
  if new.winner_manager_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE'
     and new.winner_manager_id is not distinct from old.winner_manager_id
     and new.trophy_tier_id is not distinct from old.trophy_tier_id
     and new.season is not distinct from old.season then
    return new;
  end if;

  select t.league_name, t.division_name
  into league_value, division_value
  from public.trophy_tiers t
  where t.id = new.trophy_tier_id;

  select coalesce(
    nullif(btrim(new.winner_manager_name), ''),
    nullif(btrim(p.manager_handle), ''),
    nullif(btrim(p.gamertag), ''),
    nullif(btrim(p.full_name), ''),
    'Manager'
  )
  into winner_name_value
  from public.profiles p
  where p.id = new.winner_manager_id;

  insert into public.notifications (user_id, event_key, event_type, message)
  values (
    new.winner_manager_id,
    'league-winner:' || new.id::text || ':' || new.winner_manager_id::text,
    'competition_winner_congratulations',
    'Congratulations, ' || coalesce(winner_name_value, 'Manager')
      || '! You won ' || coalesce(league_value, 'your league')
      || case when division_value is null then '' else ' · ' || division_value end
      || ' for Season ' || new.season::text || '.'
  )
  on conflict (user_id, event_key) do nothing;

  return new;
end;
$$;

revoke all on function public.notify_league_history_winner()
  from public, anon, authenticated;
drop trigger if exists notify_league_history_winner on public.season_histories;
create trigger notify_league_history_winner
  after insert or update of winner_manager_id, trophy_tier_id, season
  on public.season_histories
  for each row execute function public.notify_league_history_winner();

create or replace function public.notify_cup_history_winner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.winner_manager_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE'
     and new.winner_manager_id is not distinct from old.winner_manager_id
     and new.cup_config_id is not distinct from old.cup_config_id then
    return new;
  end if;

  insert into public.notifications (user_id, event_key, event_type, message)
  values (
    new.winner_manager_id,
    'cup-winner:' || new.id::text || ':' || new.winner_manager_id::text,
    'competition_winner_congratulations',
    'Congratulations, ' || coalesce(nullif(btrim(new.winner_manager_name), ''), 'Manager')
      || '! ' || coalesce(nullif(btrim(new.winner_club_name), ''), 'Your club')
      || ' won the ' || new.cup_name || ' for Season ' || new.season::text || '.'
  )
  on conflict (user_id, event_key) do nothing;

  return new;
end;
$$;

revoke all on function public.notify_cup_history_winner()
  from public, anon, authenticated;
drop trigger if exists notify_cup_history_winner on public.cup_histories;
create trigger notify_cup_history_winner
  after insert or update of winner_manager_id, cup_config_id
  on public.cup_histories
  for each row execute function public.notify_cup_history_winner();

create or replace function public.record_cup_history(
  cup_config_id_input uuid,
  winner_club_id_input uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  config_row record;
  club_name_value text;
  manager_id_value uuid;
  manager_name_value text;
  history_id uuid;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select cfg.id, cfg.season_year, cup.display_name
  into config_row
  from public.cup_configurations cfg
  join public.cup_competitions cup on cup.id = cfg.cup_id
  where cfg.id = cup_config_id_input;
  if not found then
    raise exception 'Cup configuration not found';
  end if;

  select club.club_name into club_name_value
  from public.league_clubs club
  where club.id = winner_club_id_input;
  if not found then
    raise exception 'Winning club not found';
  end if;

  select assignment.player_id into manager_id_value
  from public.season_club_assignments assignment
  where assignment.club_id = winner_club_id_input
    and assignment.season_year = config_row.season_year;
  if manager_id_value is null then
    raise exception 'No manager assignment exists for the winning club in season %', config_row.season_year;
  end if;

  select coalesce(
    nullif(btrim(profile.manager_handle), ''),
    nullif(btrim(profile.gamertag), ''),
    nullif(btrim(profile.full_name), ''),
    nullif(btrim(profile.email), '')
  )
  into manager_name_value
  from public.profiles profile
  where profile.id = manager_id_value;

  insert into public.cup_histories (
    cup_config_id, season, cup_name, winner_club_id, winner_club_name,
    winner_manager_id, winner_manager_name
  ) values (
    config_row.id, config_row.season_year, config_row.display_name,
    winner_club_id_input, club_name_value, manager_id_value, manager_name_value
  )
  on conflict (cup_config_id) do update set
    season = excluded.season,
    cup_name = excluded.cup_name,
    winner_club_id = excluded.winner_club_id,
    winner_club_name = excluded.winner_club_name,
    winner_manager_id = excluded.winner_manager_id,
    winner_manager_name = excluded.winner_manager_name
  returning id into history_id;

  return history_id;
end;
$$;

revoke all on function public.record_cup_history(uuid, uuid) from public, anon;
grant execute on function public.record_cup_history(uuid, uuid) to authenticated;

create or replace function public.get_cup_history()
returns table (
  id uuid,
  cup_config_id uuid,
  season integer,
  cup_name text,
  winner_club_id uuid,
  winner_club_name text,
  winner_manager_id uuid,
  winner_manager_name text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select history.id, history.cup_config_id, history.season, history.cup_name,
    history.winner_club_id, history.winner_club_name,
    history.winner_manager_id, history.winner_manager_name, history.created_at
  from public.cup_histories history
  order by history.season desc, history.cup_name;
$$;
revoke all on function public.get_cup_history() from public;
grant execute on function public.get_cup_history() to anon, authenticated;

create or replace function public.get_trophy_history()
returns table (
  id uuid, trophy_tier_id uuid, league_name text, division_name text,
  base_image_url text, season integer, winner_manager_id uuid,
  winning_manager text, winner_club_id uuid, club_name text,
  points integer, golden_glove text, golden_boot text,
  golden_glove_image_url text, golden_boot_image_url text
)
language sql stable security definer set search_path = '' as $$
  select h.id, t.id, t.league_name, t.division_name, t.base_image_url,
    h.season, h.winner_manager_id,
    coalesce(nullif(btrim(h.winner_manager_name), ''), nullif(btrim(p.manager_handle),''),
      nullif(btrim(p.gamertag),''), nullif(btrim(p.full_name),''), 'Manager unavailable'),
    h.winner_club_id, coalesce(nullif(btrim(h.winner_club_name), ''), c.club_name),
    h.points, h.golden_glove, h.golden_boot,
    'trophy-cups/special-awards/golden-glove.png',
    'trophy-cups/special-awards/golden-boot.png'
  from public.season_histories h
  join public.trophy_tiers t on t.id = h.trophy_tier_id
  left join public.profiles p on p.id = h.winner_manager_id
  left join public.league_clubs c on c.id = h.winner_club_id
  order by h.season desc, t.sort_order;
$$;
revoke all on function public.get_trophy_history() from public;
grant execute on function public.get_trophy_history() to anon, authenticated;

notify pgrst, 'reload schema';
