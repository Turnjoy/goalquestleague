-- Archive season champions into season_histories + trophy_awards once a
-- season has ended, so the winner is locked permanently (first archive wins)
-- and surfaces in the public History page, personal/club cabinets, and the
-- winner's notifications via the notify_league_history_winner trigger.

-- Deduplicate award rows: one award per tier/club/manager/season/type.
create unique index if not exists trophy_awards_dedupe_idx
  on public.trophy_awards (trophy_tier_id, club_id, manager_id, season, award_type)
  nulls not distinct;

-- Archive the champion of one tier for one season. Returns true when a new
-- history row was written; false when already archived or no standings exist.
create or replace function public.archive_tier_season_champion(
  p_tier_id uuid,
  p_season integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tier record;
  v_champion record;
  v_manager_id uuid;
  v_manager_name text;
  v_club_name text;
  v_history_id uuid;
begin
  select t.id, t.league_name, t.division_name
    into v_tier
    from public.trophy_tiers t
   where t.id = p_tier_id;
  if not found then
    return false;
  end if;

  -- Already archived: the recorded champion is final and cannot change.
  if exists (
    select 1 from public.season_histories h
     where h.trophy_tier_id = p_tier_id and h.season = p_season
  ) then
    return false;
  end if;

  select s.club_id, s.player_id, s.points
    into v_champion
    from public.standings s
   where s.league_name = v_tier.league_name
     and s.division = v_tier.division_name
     and s.season = p_season
     and s.club_id is not null
   order by s.points desc nulls last,
            coalesce(s.goal_difference, s.goal_diff) desc nulls last,
            s.goals_for desc nulls last,
            s.club_id
   limit 1;
  if not found then
    return false;
  end if;

  select a.player_id into v_manager_id
    from public.season_club_assignments a
   where a.season_year = p_season and a.club_id = v_champion.club_id;
  v_manager_id := coalesce(v_manager_id, v_champion.player_id);

  select coalesce(nullif(btrim(p.manager_handle), ''),
                  nullif(btrim(p.gamertag), ''),
                  nullif(btrim(p.full_name), ''),
                  'Manager unavailable')
    into v_manager_name
    from public.profiles p
   where p.id = v_manager_id;
  v_manager_name := coalesce(v_manager_name, 'Manager unavailable');

  select c.club_name into v_club_name
    from public.league_clubs c
   where c.id = v_champion.club_id;
  v_club_name := coalesce(v_club_name, 'Club unavailable');

  insert into public.season_histories (
    trophy_tier_id, season, winner_manager_id, winner_club_id,
    winner_manager_name, winner_club_name, points
  ) values (
    p_tier_id, p_season, v_manager_id, v_champion.club_id,
    v_manager_name, v_club_name, v_champion.points
  )
  on conflict (trophy_tier_id, season) do nothing
  returning id into v_history_id;

  if v_history_id is null then
    return false;
  end if;

  if v_manager_id is not null then
    insert into public.trophy_awards (
      trophy_tier_id, club_id, manager_id, season, award_type
    ) values (
      p_tier_id, v_champion.club_id, v_manager_id, p_season, 'personal'
    )
    on conflict (trophy_tier_id, club_id, manager_id, season, award_type) do nothing;
  end if;

  return true;
end;
$$;

revoke all on function public.archive_tier_season_champion(uuid, integer) from public;

-- Archive every tier whose season has ended (stop_date passed or calendar
-- expired) and has standings but no history row yet. Returns rows archived.
create or replace function public.archive_due_season_champions()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tier record;
  v_season integer;
  v_archived integer := 0;
begin
  for v_tier in
    select t.id, t.league_name, t.division_name
      from public.trophy_tiers t
  loop
    select max(s.season) into v_season
      from public.standings s
     where s.league_name = v_tier.league_name
       and s.division = v_tier.division_name
       and exists (
         select 1 from public.season_calendars sc
          where sc.division = v_tier.division_name
            and sc.season_year = s.season
            and (sc.is_expired or (sc.stop_date is not null and sc.stop_date <= current_date))
       );
    if v_season is not null
       and public.archive_tier_season_champion(v_tier.id, v_season) then
      v_archived := v_archived + 1;
    end if;
  end loop;
  return v_archived;
end;
$$;

revoke all on function public.archive_due_season_champions() from public;

-- Auto-archive when a season calendar is marked expired.
create or replace function public.trg_archive_champions_on_season_expiry()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tier_id uuid;
begin
  if new.is_expired and not coalesce(old.is_expired, false) then
    select t.id into v_tier_id
      from public.trophy_tiers t
     where t.division_name = new.division;
    if v_tier_id is not null then
      perform public.archive_tier_season_champion(v_tier_id, new.season_year);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists season_calendars_archive_champions on public.season_calendars;
create trigger season_calendars_archive_champions
  after update on public.season_calendars
  for each row execute function public.trg_archive_champions_on_season_expiry();

-- Admin entry points: run the sweep for all due seasons, or archive a
-- specific season directly (admin override, bypasses the ended-season check).
create or replace function public.admin_archive_season_champions(
  p_season integer default null
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tier record;
  v_season integer;
  v_archived integer := 0;
begin
  if not public.is_admin() then
    raise exception 'Only admins can archive season champions';
  end if;

  if p_season is not null then
    for v_tier in select id from public.trophy_tiers loop
      if public.archive_tier_season_champion(v_tier.id, p_season) then
        v_archived := v_archived + 1;
      end if;
    end loop;
    return v_archived;
  end if;

  return public.archive_due_season_champions();
end;
$$;

revoke all on function public.admin_archive_season_champions(integer) from public;
grant execute on function public.admin_archive_season_champions(integer) to authenticated;
