-- Reuse the two shared special-award images for completed cup seasons.
alter table public.cup_histories
  add column if not exists golden_glove text,
  add column if not exists golden_boot text;

-- The return shape changes, so drop and recreate the public projection.
drop function if exists public.get_cup_history();
create function public.get_cup_history()
returns table (
  id uuid,
  cup_config_id uuid,
  season integer,
  cup_name text,
  winner_club_id uuid,
  winner_club_name text,
  winner_manager_id uuid,
  winner_manager_name text,
  created_at timestamptz,
  golden_glove text,
  golden_boot text,
  golden_glove_image_url text,
  golden_boot_image_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select history.id, history.cup_config_id, history.season, history.cup_name,
    history.winner_club_id, history.winner_club_name,
    history.winner_manager_id, history.winner_manager_name, history.created_at,
    history.golden_glove, history.golden_boot,
    'trophy-cups/special-awards/golden-glove.png',
    'trophy-cups/special-awards/golden-boot.png'
  from public.cup_histories history
  order by history.season desc, history.cup_name;
$$;
revoke all on function public.get_cup_history() from public;
grant execute on function public.get_cup_history() to anon, authenticated;
