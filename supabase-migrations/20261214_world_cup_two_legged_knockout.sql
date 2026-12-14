-- Two-legged knockout support for the Elite World Cup.
-- When world_cup_tournaments.knockout_format = 'two_legged', every knockout
-- tie is stored as two world_cup_fixtures rows sharing the same match_number:
-- leg 1 (home vs away) and leg 2 (away vs home). Tie winners are decided on
-- aggregate goals across both legs, then aggregate penalty shootout, then the
-- second-leg result, then the first-leg result.

-- Requires 20261214_world_cup_knockout_format.sql (knockout_format column).

-- Returns one row per completed tie in a knockout round, ordered by the tie's
-- lowest match_number. winner_id/loser_id are null-free because incomplete
-- ties are excluded; callers validate the expected tie count.
create or replace function public.get_world_cup_tie_winners(
  p_tournament_id uuid,
  p_round public.world_cup_knockout_round
)
returns table (tie_position int, winner_id uuid, loser_id uuid)
language sql
stable
security definer
set search_path = public
as $$
  with expected as (
    select case
      when t.knockout_format = 'two_legged' then 2
      else 1
    end as legs
    from public.world_cup_tournaments t
    where t.id = p_tournament_id
  ),
  ties as (
    select
      least(f.home_country_id, f.away_country_id) as team_low,
      greatest(f.home_country_id, f.away_country_id) as team_high,
      min(f.match_number) as tie_number,
      count(*) as fixture_count,
      count(*) filter (where f.status = 'completed') as completed_count
    from public.world_cup_fixtures f
    where f.tournament_id = p_tournament_id
      and f.match_type = 'knockout'
      and f.knockout_round = p_round
    group by 1, 2
  ),
  complete_ties as (
    select t.*
    from ties t
    cross join expected e
    where t.fixture_count = e.legs
      and t.completed_count = e.legs
  ),
  scored as (
    select
      t.tie_number,
      t.team_low,
      t.team_high,
      sum(case when f.home_country_id = t.team_low
               then coalesce(f.home_score, 0) else coalesce(f.away_score, 0) end) as low_goals,
      sum(case when f.home_country_id = t.team_low
               then coalesce(f.away_score, 0) else coalesce(f.home_score, 0) end) as high_goals,
      sum(case when f.home_country_id = t.team_low
               then coalesce(f.home_penalty_shootout, 0) else coalesce(f.away_penalty_shootout, 0) end) as low_pens,
      sum(case when f.home_country_id = t.team_low
               then coalesce(f.away_penalty_shootout, 0) else coalesce(f.home_penalty_shootout, 0) end) as high_pens
    from complete_ties t
    join public.world_cup_fixtures f
      on f.tournament_id = p_tournament_id
     and f.match_type = 'knockout'
     and f.knockout_round = p_round
     and f.status = 'completed'
     and least(f.home_country_id, f.away_country_id) = t.team_low
     and greatest(f.home_country_id, f.away_country_id) = t.team_high
    group by t.tie_number, t.team_low, t.team_high
  ),
  decided as (
    select
      s.tie_number,
      s.team_low,
      s.team_high,
      case
        when s.low_goals > s.high_goals then s.team_low
        when s.high_goals > s.low_goals then s.team_high
        when s.low_pens > s.high_pens then s.team_low
        when s.high_pens > s.low_pens then s.team_high
        else coalesce(
          (
            select case
              when f2.away_score > f2.home_score then f2.away_country_id
              when f2.home_score > f2.away_score then f2.home_country_id
            end
            from public.world_cup_fixtures f2
            where f2.tournament_id = p_tournament_id
              and f2.match_type = 'knockout'
              and f2.knockout_round = p_round
              and f2.status = 'completed'
              and f2.leg = 2
              and least(f2.home_country_id, f2.away_country_id) = s.team_low
              and greatest(f2.home_country_id, f2.away_country_id) = s.team_high
            order by f2.id
            limit 1
          ),
          (
            select case
              when f1.away_score > f1.home_score then f1.away_country_id
              when f1.home_score > f1.away_score then f1.home_country_id
            end
            from public.world_cup_fixtures f1
            where f1.tournament_id = p_tournament_id
              and f1.match_type = 'knockout'
              and f1.knockout_round = p_round
              and f1.status = 'completed'
              and f1.leg = 1
              and least(f1.home_country_id, f1.away_country_id) = s.team_low
              and greatest(f1.home_country_id, f1.away_country_id) = s.team_high
            order by f1.id
            limit 1
          ),
          s.team_high
        )
      end as winner_id
    from scored s
  )
  select
    row_number() over (order by d.tie_number)::int as tie_position,
    d.winner_id,
    case when d.winner_id = d.team_low then d.team_high else d.team_low end as loser_id
  from decided d;
$$;

grant execute on function public.get_world_cup_tie_winners(uuid, public.world_cup_knockout_round)
  to authenticated;

-- Round of 32 (opening_round): positions 1-4 from each group, two-legged aware.
create or replace function public.generate_world_cup_knockout_fixtures(tournament_id_input uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  group_letters text[];
  home_team uuid;
  away_team uuid;
  fixture_count int := 0;
  match_number int := 1;
  group_index int;
  seed int;
  existing_ties int;
  two_legged boolean;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select knockout_format = 'two_legged' into two_legged
  from public.world_cup_tournaments
  where id = tournament_id_input;

  select count(*) into existing_ties
  from (
    select 1
    from public.world_cup_fixtures
    where tournament_id = tournament_id_input
      and match_type = 'knockout'
      and knockout_round = 'opening_round'
    group by least(home_country_id, away_country_id),
             greatest(home_country_id, away_country_id)
  ) ties;

  if existing_ties = 16 then
    return 0;
  end if;

  if exists (
    select 1 from public.world_cup_fixtures
    where tournament_id = tournament_id_input
      and match_type = 'knockout'
      and knockout_round = 'opening_round'
      and (status <> 'scheduled' or home_score is not null or away_score is not null)
  ) then
    raise exception 'Existing opening-round fixtures contain results and cannot be replaced automatically';
  end if;

  delete from public.world_cup_fixtures
  where tournament_id = tournament_id_input
    and match_type = 'knockout'
    and knockout_round = 'opening_round';

  select array_agg(groups.group_letter order by groups.group_letter)
  into group_letters
  from (
    select distinct group_letter
    from public.world_cup_standings
    where tournament_id = tournament_id_input
  ) groups;

  if coalesce(array_length(group_letters, 1), 0) <> 8 then
    raise exception 'World Cup requires exactly 8 groups before generating the Round of 32';
  end if;

  if exists (
    select 1
    from unnest(group_letters) as groups(group_letter)
    where (
      select count(*) from public.world_cup_standings s
      where s.tournament_id = tournament_id_input
        and s.group_letter = groups.group_letter
        and s.position between 1 and 5
    ) <> 5 or (
      select min(s.played) from public.world_cup_standings s
      where s.tournament_id = tournament_id_input
        and s.group_letter = groups.group_letter
    ) < 8
  ) then
    raise exception 'All eight groups must have complete standings before generating knockout fixtures';
  end if;

  update public.world_cup_standings
  set advanced = (position between 1 and 4)
  where tournament_id = tournament_id_input;

  -- Pair the top four from one group against positions 4 through 1
  -- from the opposite group (A-H, B-G, C-F, D-E).
  for group_index in 1..4 loop
    for seed in 1..4 loop
      select country_id into home_team
      from public.world_cup_standings
      where tournament_id = tournament_id_input
        and group_letter = group_letters[group_index]
        and position = seed;

      select country_id into away_team
      from public.world_cup_standings
      where tournament_id = tournament_id_input
        and group_letter = group_letters[9 - group_index]
        and position = 5 - seed;

      if home_team is null or away_team is null or home_team = away_team then
        raise exception 'Could not create a valid Round of 32 pairing';
      end if;

      insert into public.world_cup_fixtures (
        tournament_id, match_type, knockout_round, leg,
        home_country_id, away_country_id, match_number
      ) values (
        tournament_id_input, 'knockout', 'opening_round', 1,
        home_team, away_team, match_number
      );
      fixture_count := fixture_count + 1;

      if two_legged then
        insert into public.world_cup_fixtures (
          tournament_id, match_type, knockout_round, leg,
          home_country_id, away_country_id, match_number
        ) values (
          tournament_id_input, 'knockout', 'opening_round', 2,
          away_team, home_team, match_number
        );
        fixture_count := fixture_count + 1;
      end if;

      match_number := match_number + 1;
    end loop;
  end loop;

  update public.world_cup_tournaments
  set current_round = 'opening_round'
  where id = tournament_id_input;

  return fixture_count;
end;
$$;

create or replace function public.generate_world_cup_round_of_16(tournament_id_input uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  round_of_32_winners uuid[];
  fixture_count int := 0;
  match_number int := 1;
  two_legged boolean;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  if exists (
    select 1 from public.world_cup_fixtures
    where tournament_id = tournament_id_input
      and match_type = 'knockout'
      and knockout_round = 'round_of_16'
  ) then
    return 0;
  end if;

  select array_agg(winner_id order by tie_position)
  into round_of_32_winners
  from public.get_world_cup_tie_winners(tournament_id_input, 'opening_round');

  if coalesce(array_length(round_of_32_winners, 1), 0) <> 16 then
    raise exception 'All 16 Round of 32 ties must be completed with a winner before generating the Round of 16';
  end if;

  select knockout_format = 'two_legged' into two_legged
  from public.world_cup_tournaments
  where id = tournament_id_input;

  for match_number in 1..8 loop
    insert into public.world_cup_fixtures (
      tournament_id, match_type, knockout_round, leg,
      home_country_id, away_country_id, match_number
    ) values (
      tournament_id_input, 'knockout', 'round_of_16', 1,
      round_of_32_winners[match_number],
      round_of_32_winners[17 - match_number],
      match_number
    );
    fixture_count := fixture_count + 1;

    if two_legged then
      insert into public.world_cup_fixtures (
        tournament_id, match_type, knockout_round, leg,
        home_country_id, away_country_id, match_number
      ) values (
        tournament_id_input, 'knockout', 'round_of_16', 2,
        round_of_32_winners[17 - match_number],
        round_of_32_winners[match_number],
        match_number
      );
      fixture_count := fixture_count + 1;
    end if;
  end loop;

  update public.world_cup_tournaments
  set current_round = 'round_of_16'
  where id = tournament_id_input;

  return fixture_count;
end;
$$;

create or replace function public.generate_world_cup_quarter_finals(tournament_id_input uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  round_of_16_winners uuid[];
  fixture_count int := 0;
  match_number int;
  two_legged boolean;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select array_agg(winner_id order by tie_position)
  into round_of_16_winners
  from public.get_world_cup_tie_winners(tournament_id_input, 'round_of_16');

  if coalesce(array_length(round_of_16_winners, 1), 0) <> 8 then
    raise exception 'Round of 16 must be completed with 8 winners';
  end if;

  select knockout_format = 'two_legged' into two_legged
  from public.world_cup_tournaments
  where id = tournament_id_input;

  -- 1v8, 2v7, 3v6, 4v5
  for match_number in 1..4 loop
    insert into public.world_cup_fixtures (
      tournament_id, match_type, knockout_round, leg,
      home_country_id, away_country_id, match_number
    ) values (
      tournament_id_input, 'knockout', 'quarter_final', 1,
      round_of_16_winners[match_number],
      round_of_16_winners[9 - match_number],
      match_number
    );
    fixture_count := fixture_count + 1;

    if two_legged then
      insert into public.world_cup_fixtures (
        tournament_id, match_type, knockout_round, leg,
        home_country_id, away_country_id, match_number
      ) values (
        tournament_id_input, 'knockout', 'quarter_final', 2,
        round_of_16_winners[9 - match_number],
        round_of_16_winners[match_number],
        match_number
      );
      fixture_count := fixture_count + 1;
    end if;
  end loop;

  update public.world_cup_tournaments
  set current_round = 'quarter_final'
  where id = tournament_id_input;

  return fixture_count;
end;
$$;

create or replace function public.generate_world_cup_semi_finals(tournament_id_input uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  quarter_final_winners uuid[];
  fixture_count int := 0;
  match_number int;
  two_legged boolean;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select array_agg(winner_id order by tie_position)
  into quarter_final_winners
  from public.get_world_cup_tie_winners(tournament_id_input, 'quarter_final');

  if coalesce(array_length(quarter_final_winners, 1), 0) <> 4 then
    raise exception 'Quarter-finals must be completed with 4 winners';
  end if;

  select knockout_format = 'two_legged' into two_legged
  from public.world_cup_tournaments
  where id = tournament_id_input;

  -- 1v4, 2v3
  for match_number in 1..2 loop
    insert into public.world_cup_fixtures (
      tournament_id, match_type, knockout_round, leg,
      home_country_id, away_country_id, match_number
    ) values (
      tournament_id_input, 'knockout', 'semi_final', 1,
      quarter_final_winners[match_number],
      quarter_final_winners[5 - match_number],
      match_number
    );
    fixture_count := fixture_count + 1;

    if two_legged then
      insert into public.world_cup_fixtures (
        tournament_id, match_type, knockout_round, leg,
        home_country_id, away_country_id, match_number
      ) values (
        tournament_id_input, 'knockout', 'semi_final', 2,
        quarter_final_winners[5 - match_number],
        quarter_final_winners[match_number],
        match_number
      );
      fixture_count := fixture_count + 1;
    end if;
  end loop;

  update public.world_cup_tournaments
  set current_round = 'semi_final'
  where id = tournament_id_input;

  return fixture_count;
end;
$$;

create or replace function public.generate_world_cup_final(tournament_id_input uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  semi_final_winners uuid[];
  semi_final_losers uuid[];
  fixture_count int := 0;
  two_legged boolean;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  select
    array_agg(winner_id order by tie_position),
    array_agg(loser_id order by tie_position)
  into semi_final_winners, semi_final_losers
  from public.get_world_cup_tie_winners(tournament_id_input, 'semi_final');

  if coalesce(array_length(semi_final_winners, 1), 0) <> 2
     or coalesce(array_length(semi_final_losers, 1), 0) <> 2 then
    raise exception 'Semi-finals must be completed';
  end if;

  select knockout_format = 'two_legged' into two_legged
  from public.world_cup_tournaments
  where id = tournament_id_input;

  -- Third-place match
  insert into public.world_cup_fixtures (
    tournament_id, match_type, knockout_round, leg,
    home_country_id, away_country_id, match_number
  ) values (
    tournament_id_input, 'knockout', 'third_place', 1,
    semi_final_losers[1], semi_final_losers[2], 1
  );
  fixture_count := fixture_count + 1;

  if two_legged then
    insert into public.world_cup_fixtures (
      tournament_id, match_type, knockout_round, leg,
      home_country_id, away_country_id, match_number
    ) values (
      tournament_id_input, 'knockout', 'third_place', 2,
      semi_final_losers[2], semi_final_losers[1], 1
    );
    fixture_count := fixture_count + 1;
  end if;

  -- Final
  insert into public.world_cup_fixtures (
    tournament_id, match_type, knockout_round, leg,
    home_country_id, away_country_id, match_number
  ) values (
    tournament_id_input, 'knockout', 'final', 1,
    semi_final_winners[1], semi_final_winners[2], 2
  );
  fixture_count := fixture_count + 1;

  if two_legged then
    insert into public.world_cup_fixtures (
      tournament_id, match_type, knockout_round, leg,
      home_country_id, away_country_id, match_number
    ) values (
      tournament_id_input, 'knockout', 'final', 2,
      semi_final_winners[2], semi_final_winners[1], 2
    );
    fixture_count := fixture_count + 1;
  end if;

  update public.world_cup_tournaments
  set current_round = 'final'
  where id = tournament_id_input;

  return fixture_count;
end;
$$;
