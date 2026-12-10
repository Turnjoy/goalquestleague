-- GoalQuest trophies, public history, and public standings access.
-- Upload image/achievement/processed/<league>/<division>.png to the public trophy-cups bucket.
create table if not exists public.trophy_tiers (
  id uuid primary key default gen_random_uuid(),
  league_name text not null,
  division_name text not null,
  trophy_slug text not null unique,
  base_image_url text not null,
  sort_order integer not null unique,
  created_at timestamptz not null default now(),
  unique (league_name, division_name)
);

create table if not exists public.trophy_awards (
  id uuid primary key default gen_random_uuid(),
  trophy_tier_id uuid not null references public.trophy_tiers(id) on delete restrict,
  club_id uuid references public.league_clubs(id) on delete restrict,
  manager_id uuid not null references public.profiles(id) on delete restrict,
  season integer not null,
  award_type text not null check (award_type in ('personal','club')),
  created_at timestamptz not null default now()
);
create index if not exists trophy_awards_manager_season_idx on public.trophy_awards(manager_id, season desc);
create index if not exists trophy_awards_club_season_idx on public.trophy_awards(club_id, season desc);

create table if not exists public.season_histories (
  id uuid primary key default gen_random_uuid(),
  trophy_tier_id uuid not null references public.trophy_tiers(id) on delete restrict,
  season integer not null,
  winner_manager_id uuid references public.profiles(id) on delete set null,
  winner_club_id uuid references public.league_clubs(id) on delete set null,
  points integer,
  golden_glove text,
  golden_boot text,
  created_at timestamptz not null default now(),
  unique (trophy_tier_id, season)
);

insert into public.trophy_tiers (league_name, division_name, trophy_slug, base_image_url, sort_order)
values
  ('Apex Football League', 'Premier', 'apex-football-league/premier', 'trophy-cups/apex-football-league/premier.png', 1),
  ('Apex Football League', 'Apex Vanguard', 'apex-football-league/apex-vanguard', 'trophy-cups/apex-football-league/apex-vanguard.png', 2),
  ('Apex Football League', 'Apex Arena', 'apex-football-league/apex-arena', 'trophy-cups/apex-football-league/apex-arena.png', 3),
  ('Apex Football League', 'Apex Circuit', 'apex-football-league/apex-circuit', 'trophy-cups/apex-football-league/apex-circuit.png', 4),
  ('Apex Football League', 'Apex Outpost', 'apex-football-league/apex-outpost', 'trophy-cups/apex-football-league/apex-outpost.png', 5),
  ('Crown Super League', 'Royal', 'crown-super-league/royal', 'trophy-cups/crown-super-league/royal.png', 6),
  ('Crown Super League', 'Sovereign', 'crown-super-league/sovereign', 'trophy-cups/crown-super-league/sovereign.png', 7),
  ('Crown Super League', 'Throne', 'crown-super-league/throne', 'trophy-cups/crown-super-league/throne.png', 8),
  ('Crown Super League', 'Regency', 'crown-super-league/regency', 'trophy-cups/crown-super-league/regency.png', 9),
  ('Crown Super League', 'Manor', 'crown-super-league/manor', 'trophy-cups/crown-super-league/manor.png', 10),
  ('Diamond Elite League', 'Elite', 'diamond-elite-league/elite', 'trophy-cups/diamond-elite-league/elite.png', 11),
  ('Diamond Elite League', 'Prism', 'diamond-elite-league/prism', 'trophy-cups/diamond-elite-league/prism.png', 12),
  ('Diamond Elite League', 'Facet', 'diamond-elite-league/facet', 'trophy-cups/diamond-elite-league/facet.png', 13),
  ('Diamond Elite League', 'Vault', 'diamond-elite-league/vault', 'trophy-cups/diamond-elite-league/vault.png', 14),
  ('Diamond Elite League', 'Core', 'diamond-elite-league/core', 'trophy-cups/diamond-elite-league/core.png', 15),
  ('Platinum Champions League', 'Championship', 'platinum-champions-league/championship', 'trophy-cups/platinum-champions-league/championship.png', 16),
  ('Platinum Champions League', 'Masters', 'platinum-champions-league/masters', 'trophy-cups/platinum-champions-league/masters.png', 17),
  ('Platinum Champions League', 'Citadel', 'platinum-champions-league/citadel', 'trophy-cups/platinum-champions-league/citadel.png', 18),
  ('Platinum Champions League', 'Forge', 'platinum-champions-league/forge', 'trophy-cups/platinum-champions-league/forge.png', 19),
  ('Platinum Champions League', 'Crucible', 'platinum-champions-league/crucible', 'trophy-cups/platinum-champions-league/crucible.png', 20),
  ('Gold Masters League', 'Grandmaster', 'gold-masters-league/grandmaster', 'trophy-cups/gold-masters-league/grandmaster.png', 21),
  ('Gold Masters League', 'Aurum', 'gold-masters-league/aurum', 'trophy-cups/gold-masters-league/aurum.png', 22),
  ('Gold Masters League', 'Bullion', 'gold-masters-league/bullion', 'trophy-cups/gold-masters-league/bullion.png', 23),
  ('Gold Masters League', 'Reserve', 'gold-masters-league/reserve', 'trophy-cups/gold-masters-league/reserve.png', 24),
  ('Gold Masters League', 'Ingot', 'gold-masters-league/ingot', 'trophy-cups/gold-masters-league/ingot.png', 25),
  ('Silver Stars League', 'Supernova', 'silver-stars-league/supernova', 'trophy-cups/silver-stars-league/supernova.png', 26),
  ('Silver Stars League', 'Sterling', 'silver-stars-league/sterling', 'trophy-cups/silver-stars-league/sterling.png', 27),
  ('Silver Stars League', 'Comet', 'silver-stars-league/comet', 'trophy-cups/silver-stars-league/comet.png', 28),
  ('Silver Stars League', 'Orbit', 'silver-stars-league/orbit', 'trophy-cups/silver-stars-league/orbit.png', 29),
  ('Silver Stars League', 'Horizon', 'silver-stars-league/horizon', 'trophy-cups/silver-stars-league/horizon.png', 30),
  ('Bronze Victory League', 'Triumph', 'bronze-victory-league/triumph', 'trophy-cups/bronze-victory-league/triumph.png', 31),
  ('Bronze Victory League', 'Valor', 'bronze-victory-league/valor', 'trophy-cups/bronze-victory-league/valor.png', 32),
  ('Bronze Victory League', 'Conquest', 'bronze-victory-league/conquest', 'trophy-cups/bronze-victory-league/conquest.png', 33),
  ('Bronze Victory League', 'Legion', 'bronze-victory-league/legion', 'trophy-cups/bronze-victory-league/legion.png', 34),
  ('Bronze Victory League', 'Garrison', 'bronze-victory-league/garrison', 'trophy-cups/bronze-victory-league/garrison.png', 35),
  ('Copper Legends League', 'Mythic', 'copper-legends-league/mythic', 'trophy-cups/copper-legends-league/mythic.png', 36),
  ('Copper Legends League', 'Odyssey', 'copper-legends-league/odyssey', 'trophy-cups/copper-legends-league/odyssey.png', 37),
  ('Copper Legends League', 'Saga', 'copper-legends-league/saga', 'trophy-cups/copper-legends-league/saga.png', 38),
  ('Copper Legends League', 'Relic', 'copper-legends-league/relic', 'trophy-cups/copper-legends-league/relic.png', 39),
  ('Copper Legends League', 'Roots', 'copper-legends-league/roots', 'trophy-cups/copper-legends-league/roots.png', 40),
  ('Iron Warriors League', 'Iron Fortress', 'iron-warriors-league/iron-fortress', 'trophy-cups/iron-warriors-league/iron-fortress.png', 41),
  ('Iron Warriors League', 'Vanguard Bastion', 'iron-warriors-league/vanguard-bastion', 'trophy-cups/iron-warriors-league/vanguard-bastion.png', 42),
  ('Iron Warriors League', 'Steel Bulwark', 'iron-warriors-league/steel-bulwark', 'trophy-cups/iron-warriors-league/steel-bulwark.png', 43),
  ('Iron Warriors League', 'Armor Citadel', 'iron-warriors-league/armor-citadel', 'trophy-cups/iron-warriors-league/armor-citadel.png', 44),
  ('Iron Warriors League', 'Siege Ground', 'iron-warriors-league/siege-ground', 'trophy-cups/iron-warriors-league/siege-ground.png', 45),
  ('Steel Titans League', 'Titan Core', 'steel-titans-league/titan-core', 'trophy-cups/steel-titans-league/titan-core.png', 46),
  ('Steel Titans League', 'Colossus Ring', 'steel-titans-league/colossus-ring', 'trophy-cups/steel-titans-league/colossus-ring.png', 47),
  ('Steel Titans League', 'Alloy Arena', 'steel-titans-league/alloy-arena', 'trophy-cups/steel-titans-league/alloy-arena.png', 48),
  ('Steel Titans League', 'Forge Circuit', 'steel-titans-league/forge-circuit', 'trophy-cups/steel-titans-league/forge-circuit.png', 49),
  ('Steel Titans League', 'Metal Vanguard', 'steel-titans-league/metal-vanguard', 'trophy-cups/steel-titans-league/metal-vanguard.png', 50)
on conflict (league_name, division_name) do update set
  trophy_slug = excluded.trophy_slug,
  base_image_url = excluded.base_image_url;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('trophy-cups','trophy-cups',true,10485760,array['image/png'])
on conflict (id) do update set public = true, file_size_limit = 10485760, allowed_mime_types = array['image/png'];

drop policy if exists trophy_cups_public_read on storage.objects;
create policy trophy_cups_public_read on storage.objects for select to anon, authenticated
  using (bucket_id = 'trophy-cups');
drop policy if exists trophy_cups_admin_insert on storage.objects;
create policy trophy_cups_admin_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'trophy-cups' and public.is_admin());
drop policy if exists trophy_cups_admin_update on storage.objects;
create policy trophy_cups_admin_update on storage.objects for update to authenticated
  using (bucket_id = 'trophy-cups' and public.is_admin())
  with check (bucket_id = 'trophy-cups' and public.is_admin());

grant select on public.trophy_tiers, public.season_histories to anon, authenticated;
grant select on public.trophy_awards to anon, authenticated;
grant insert, update, delete on public.trophy_awards to authenticated;
grant insert, update, delete on public.trophy_tiers, public.season_histories to authenticated;

alter table public.trophy_tiers enable row level security;
alter table public.trophy_awards enable row level security;
alter table public.season_histories enable row level security;
drop policy if exists trophy_tiers_public_read on public.trophy_tiers;
create policy trophy_tiers_public_read on public.trophy_tiers for select to anon, authenticated using (true);
drop policy if exists trophy_tiers_admin_write on public.trophy_tiers;
create policy trophy_tiers_admin_write on public.trophy_tiers for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists trophy_awards_participant_read on public.trophy_awards;
create policy trophy_awards_participant_read on public.trophy_awards for select to anon, authenticated
  using (award_type = 'club' or manager_id = auth.uid() or (club_id is not null and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.club_id = trophy_awards.club_id
  )) or public.is_admin());
drop policy if exists trophy_awards_admin_write on public.trophy_awards;
create policy trophy_awards_admin_write on public.trophy_awards for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists season_histories_public_read on public.season_histories;
create policy season_histories_public_read on public.season_histories for select to anon, authenticated using (true);
drop policy if exists season_histories_admin_write on public.season_histories;
create policy season_histories_admin_write on public.season_histories for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Public archive projection exposes exactly the requested historical fields.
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
    coalesce(nullif(btrim(p.manager_handle),''),nullif(btrim(p.gamertag),''),nullif(btrim(p.full_name),''),'Manager unavailable'),
    h.winner_club_id, c.club_name, h.points, h.golden_glove, h.golden_boot,
    'trophy-cups/special-awards/golden-glove.png',
    'trophy-cups/special-awards/golden-boot.png'
  from public.season_histories h
  join public.trophy_tiers t on t.id = h.trophy_tier_id
  left join public.profiles p on p.id = h.winner_manager_id
  left join public.league_clubs c on c.id = h.winner_club_id
  order by h.season desc, t.league_name, t.division_name;
$$;
revoke all on function public.get_trophy_history() from public;
grant execute on function public.get_trophy_history() to anon, authenticated;

-- The directory RPCs already return a deliberate public projection. This enables anon callers.
grant execute on function public.get_standings_directory(text,text,integer) to anon, authenticated;
grant execute on function public.get_standings_filter_options() to anon, authenticated;
grant select on public.league_clubs to anon, authenticated;
