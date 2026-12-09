# GoalQuest trophies

## Assets

`python scripts/build-trophy-assets.py` reads the original files in `image/achievement` without changing them. It extracts the 30 designs from the three unique 5×2 collage images, combines them with the 25 standalone images, and uses seeded farthest-point selection across perceptual hashes, RGB palette, 3×3 color composition, and 8×8 edge silhouette descriptors to choose 50 designs. It then shuffles those designs across the 10 leagues and 5 named divisions. The resulting list and source attribution are in `image/achievement/processed/manifest.json`.

Two collage crops are reserved exclusively for special awards: the hand is the Golden Glove (most clean sheets), and the boot is the Golden Boot (top goal scorer). They are exported to `special-awards/golden-glove.png` and `special-awards/golden-boot.png`; the tier selector excludes those same two source crops so they cannot appear among the 50 tier trophies.

These same two shared images are used for every league-tier history row and for cup history; there are no per-tier or per-cup duplicate assets. Cup records store Golden Glove and Golden Boot winner names in `cup_histories`.

All 52 local PNGs are under `image/achievement/processed`. The source PDF `Gold and Silver Soccer Trophy-7.pdf` was not present in the provided folder, so no PDF pages were extracted. The project logo already exists at `public/goalquest-logo.webp`.

Trophy PNGs use transparent backgrounds and contain no baked-in league or division text; the browser canvas renders the fitted plaque. To rebuild and upload the current selection, run `python scripts/build-trophy-assets.py`, then use `scripts/remove-transparent-backgrounds.py` and `scripts/upload-trophy-assets.mjs` as described above. To remove backgrounds from the existing bucket assets directly, install `rembg` with `python -m pip install rembg`, set `SUPABASE_SERVICE_ROLE_KEY` in the process environment, and run `node scripts/remove-trophy-backgrounds.mjs`. The script downloads the current 52 bucket objects, writes transparent square PNGs, and overwrites those same paths without editing source images.

## Supabase setup

1. Apply `supabase-migrations/20261208_trophy_pipeline.sql` in the Supabase SQL editor or through the project's migration workflow. It creates and seeds the tier catalog, awards and season history tables, public storage bucket, RLS rules, and the public history projection. It also grants anonymous access to the existing standings directory RPCs.
2. Upload all 52 images while keeping the paths shown in `image/achievement/processed/manifest.json`. On PowerShell, set `SUPABASE_URL` (or `VITE_SUPABASE_URL`) and `SUPABASE_SERVICE_ROLE_KEY` in the current process, then run `node scripts/upload-trophy-assets.mjs`. The service role key is only read from the environment and must not be committed or exposed in browser code.
3. Record awards in `trophy_awards` and the archived season winner/stat lines in `season_histories` through the authenticated admin database workflow. Public history is read-only. Award image personalization happens in browser memory; the site does not save personalized exports.

`base_image_url` stores the bucket-relative path (`trophy-cups/<league-slug>/<division-slug>.png`); the client resolves it with the configured Supabase project URL. Client downloads draw the base image and fitted plaque text into a canvas. They require the asset to be uploaded to the public bucket so the browser can load it without tainting the canvas.

## Routes and access

- `/standings`, `/leaderboard`, and `/history` are public routes. History uses `get_trophy_history()` so anonymous users see winner names and season facts without access to personalized downloads.
- `/dashboard` shows the signed-in manager's personal cabinet. `/clubs/:clubId/trophies` shows a club cabinet; downloads are enabled only for the recorded winner or the active, approved current manager of that club.
- Club awards are readable for public club cabinets. Personal award rows are readable only by the winning manager and admins. Tier art is public and contains no manager names.
