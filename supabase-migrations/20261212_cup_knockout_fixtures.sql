-- Add knockout fixture generation function for cups
-- Supports single_match and two_legged formats

create or replace function public.generate_cup_knockout_fixtures(config_id uuid)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  config_record public.cup_configurations%rowtype;
  participants uuid[];
  current_round_teams uuid[];
  fixture_count int := 0;
  match_number int := 1;
  round_index int := 1;
  home_team uuid;
  away_team;
  round_format public.knockout_format;
  round_name text;
  first_leg_id uuid;
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;
  
  -- Get configuration
  select * into config_record
  from public.cup_configurations
  where id = config_id;
  
  if config_record.has_group_stage then
    raise exception 'This cup has a group stage; use group fixtures generation first';
  end if;
  
  -- Get qualified participants in qualification order
  select array_agg(club_id order by qualification_rank) into participants
  from public.cup_participants
  where cup_config_id = config_id;
  
  if participants is null or array_length(participants, 1) = 0 then
    raise exception 'No qualified participants found';
  end if;
  
  -- Clear existing knockout fixtures
  delete from public.cup_fixtures
  where cup_config_id = config_id
    and round_name similar to 'Round%|Final';
  
  current_round_teams := participants;
  
  -- Generate knockout rounds
  while array_length(current_round_teams, 1) > 1 loop
    round_format := case
      when array_length(current_round_teams, 1) <= 2 then config_record.final_format
      else config_record.knockout_format
    end;
    
    -- Determine round name
    round_name := case array_length(current_round_teams, 1)
      when 2 then 'Final'
      when 4 then 'Semi-Finals'
      when 8 then 'Quarter-Finals'
      when 16 then 'Round of 16'
      when 32 then 'Round of 32'
      when 64 then 'Round of 64'
      else 'Round ' || round_index
    end;
    
    -- Generate fixtures for this round
    for i in 0..(array_length(current_round_teams, 1) / 2 - 1) loop
      home_team := current_round_teams[i * 2 + 1];
      away_team := current_round_teams[i * 2 + 2];
      
      if home_team is not null and away_team is not null then
        if round_format = 'two_legged' then
          -- First leg
          insert into public.cup_fixtures (
            cup_config_id, round_name, match_number,
            home_club_id, away_club_id,
            is_first_leg, status
          )
          values (
            config_id, round_name, match_number,
            home_team, away_team,
            true, 'scheduled'
          )
          returning id into first_leg_id;
          
          fixture_count := fixture_count + 1;
          match_number := match_number + 1;
          
          -- Second leg (reversed home/away)
          insert into public.cup_fixtures (
            cup_config_id, round_name, match_number,
            home_club_id, away_club_id,
            is_second_leg, first_leg_id, status
          )
          values (
            config_id, round_name, match_number,
            away_team, home_team,
            true, first_leg_id, 'scheduled'
          );
          
          fixture_count := fixture_count + 1;
          match_number := match_number + 1;
        else
          -- Single match
          insert into public.cup_fixtures (
            cup_config_id, round_name, match_number,
            home_club_id, away_club_id,
            status
          )
          values (
            config_id, round_name, match_number,
            home_team, away_team,
            'scheduled'
          );
          
          fixture_count := fixture_count + 1;
          match_number := match_number + 1;
        end if;
      end if;
    end loop;
    
    -- Advance to next round (placeholder logic - winners determined after matches played)
    current_round_teams := current_round_teams[1:array_length(current_round_teams, 1) / 2];
    round_index := round_index + 1;
  end loop;
  
  return fixture_count;
end;
$$;

revoke all on function public.generate_cup_knockout_fixtures(uuid) from public, anon;
grant execute on function public.generate_cup_knockout_fixtures(uuid) to authenticated;

notify pgrst, 'reload schema';
