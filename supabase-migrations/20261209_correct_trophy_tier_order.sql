-- Use the requested division ordering in the public tier catalog.
-- Shift first to avoid transient collisions with the unique sort_order index.
update public.trophy_tiers
set sort_order = sort_order + 1000;

with desired_order(trophy_slug, sort_order) as (
  values
    ('apex-football-league/premier', 1),
    ('apex-football-league/apex-vanguard', 2),
    ('apex-football-league/apex-circuit', 3),
    ('apex-football-league/apex-outpost', 4),
    ('apex-football-league/apex-arena', 5),
    ('crown-super-league/royal', 6),
    ('crown-super-league/sovereign', 7),
    ('crown-super-league/throne', 8),
    ('crown-super-league/regency', 9),
    ('crown-super-league/manor', 10),
    ('diamond-elite-league/elite', 11),
    ('diamond-elite-league/prism', 12),
    ('diamond-elite-league/vault', 13),
    ('diamond-elite-league/core', 14),
    ('diamond-elite-league/facet', 15),
    ('platinum-champions-league/championship', 16),
    ('platinum-champions-league/masters', 17),
    ('platinum-champions-league/citadel', 18),
    ('platinum-champions-league/forge', 19),
    ('platinum-champions-league/crucible', 20),
    ('gold-masters-league/grandmaster', 21),
    ('gold-masters-league/aurum', 22),
    ('gold-masters-league/bullion', 23),
    ('gold-masters-league/ingot', 24),
    ('gold-masters-league/reserve', 25),
    ('silver-stars-league/sterling', 26),
    ('silver-stars-league/supernova', 27),
    ('silver-stars-league/comet', 28),
    ('silver-stars-league/orbit', 29),
    ('silver-stars-league/horizon', 30),
    ('bronze-victory-league/valor', 31),
    ('bronze-victory-league/triumph', 32),
    ('bronze-victory-league/legion', 33),
    ('bronze-victory-league/garrison', 34),
    ('bronze-victory-league/conquest', 35),
    ('copper-legends-league/roots', 36),
    ('copper-legends-league/saga', 37),
    ('copper-legends-league/mythic', 38),
    ('copper-legends-league/odyssey', 39),
    ('copper-legends-league/relic', 40),
    ('iron-warriors-league/iron-fortress', 41),
    ('iron-warriors-league/steel-bulwark', 42),
    ('iron-warriors-league/vanguard-bastion', 43),
    ('iron-warriors-league/armor-citadel', 44),
    ('iron-warriors-league/siege-ground', 45),
    ('steel-titans-league/titan-core', 46),
    ('steel-titans-league/metal-vanguard', 47),
    ('steel-titans-league/colossus-ring', 48),
    ('steel-titans-league/forge-circuit', 49),
    ('steel-titans-league/alloy-arena', 50)
)
update public.trophy_tiers tier
set sort_order = desired_order.sort_order
from desired_order
where tier.trophy_slug = desired_order.trophy_slug;
