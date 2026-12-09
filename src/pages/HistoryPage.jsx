import { useEffect, useMemo, useState } from 'react';
import SeoMeta from '../components/SeoMeta.jsx';
import TrophyCanvas from '../components/TrophyCanvas.jsx';
import { supabase } from '../lib/supabase.js';
import { PUBLIC_SEO } from '../lib/publicSeo.js';

function trophyImage(path) {
  return `${supabase.storage.from('trophy-cups').getPublicUrl(String(path || '').replace(/^trophy-cups\//, '')).data.publicUrl}?v=20261209-special-art-v2`;
}

export default function HistoryPage() {
  const [rows, setRows] = useState([]);
  const [cupRows, setCupRows] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [season, setSeason] = useState('');
  const [league, setLeague] = useState('');
  useEffect(() => {
    let active = true;
    Promise.all([supabase.rpc('get_trophy_history'), supabase.rpc('get_cup_history')]).then(([leagueResult, cupResult]) => {
      if (!active) return;
      if (leagueResult.error || cupResult.error) setError(leagueResult.error?.message || cupResult.error?.message);
      else {
        setRows(leagueResult.data || []);
        setCupRows(cupResult.data || []);
      }
    }).catch(reason => active && setError(reason.message || 'Could not load trophy history.'))
      .finally(() => active && setLoading(false));
    return () => { active = false; };
  }, []);
  const seasons = useMemo(() => [...new Set([...rows, ...cupRows].map(row => row.season))].sort((a,b) => b-a), [rows, cupRows]);
  const leagues = useMemo(() => [...new Set(rows.map(row => row.league_name))].sort(), [rows]);
  const filtered = rows.filter(row => (!season || String(row.season) === season) && (!league || row.league_name === league));
  const filteredCups = cupRows.filter(row => !season || String(row.season) === season);
  return <article className="mx-auto max-w-7xl space-y-6 py-6">
    <SeoMeta {...PUBLIC_SEO.history} />
    <header><p className="text-sm font-black uppercase tracking-wide text-pitch">GoalQuest archives</p><h1 className="text-3xl font-black text-slate-900 dark:text-white">Season Trophy History</h1><p className="mt-2 text-slate-600 dark:text-slate-300">Browse league winners, club results, points, and individual honours. Winner downloads are available from personal and eligible club cabinets.</p></header>
    <div className="flex flex-wrap gap-3">
      <label className="text-sm font-bold">Season<select value={season} onChange={e=>setSeason(e.target.value)} className="ml-2 rounded-lg border bg-white px-3 py-2 dark:bg-slate-900"><option value="">All seasons</option>{seasons.map(value=><option key={value}>{value}</option>)}</select></label>
      <label className="text-sm font-bold">League<select value={league} onChange={e=>setLeague(e.target.value)} className="ml-2 rounded-lg border bg-white px-3 py-2 dark:bg-slate-900"><option value="">All leagues</option>{leagues.map(value=><option key={value}>{value}</option>)}</select></label>
    </div>
    {loading && <p>Loading season history…</p>}{error && <p role="alert" className="text-rose-600">{error}</p>}
    {!loading && !error && !filtered.length && !filteredCups.length && <p className="rounded-lg bg-white p-5 text-slate-600 dark:bg-slate-900">No archived winners yet.</p>}
    <div className="grid gap-5 md:grid-cols-2 xl:grid-cols-3">{filtered.map(row=><article key={row.id} className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm dark:border-slate-700 dark:bg-slate-900">
      <TrophyCanvas imageUrl={trophyImage(row.base_image_url)} league={row.league_name} division={row.division_name} club={row.club_name} manager={row.winning_manager} season={row.season} />
      <h2 className="mt-3 text-lg font-black text-slate-900 dark:text-white">{row.league_name}</h2><p className="font-semibold text-slate-600 dark:text-slate-300">{row.division_name} · Season {row.season}</p>
      <dl className="mt-3 grid grid-cols-2 gap-2 text-sm"><dt className="font-bold">Winning Manager</dt><dd>{row.winning_manager || 'Not recorded'}</dd><dt className="font-bold">Club</dt><dd>{row.club_name || 'Not recorded'}</dd><dt className="font-bold">Points</dt><dd>{row.points ?? '—'}</dd><dt className="font-bold">Golden Glove</dt><dd>{row.golden_glove || '—'}</dd><dt className="font-bold">Golden Boot</dt><dd>{row.golden_boot || '—'}</dd></dl>
      <div className="mt-4 grid grid-cols-2 gap-3 border-t border-slate-200 pt-3 dark:border-slate-700">
        <div className="flex items-center gap-2"><img src={trophyImage(row.golden_glove_image_url)} alt="Golden Glove hand trophy" className="h-16 w-16 rounded object-cover" /><p className="text-xs"><strong>Golden Glove</strong><br />Clean sheet leader<br />{row.golden_glove || 'Not recorded'}</p></div>
        <div className="flex items-center gap-2"><img src={trophyImage(row.golden_boot_image_url)} alt="Golden Boot shoe trophy" className="h-16 w-16 rounded object-cover" /><p className="text-xs"><strong>Golden Boot</strong><br />Top goal scorer<br />{row.golden_boot || 'Not recorded'}</p></div>
      </div>
    </article>)}</div>
    {!loading && !error && <section className="space-y-4">
      <header><h2 className="text-2xl font-black text-slate-900 dark:text-white">Cup History</h2><p className="text-sm text-slate-600 dark:text-slate-300">Cup winners and the same shared Golden Glove and Golden Boot awards.</p></header>
      {!filteredCups.length ? <p className="rounded-lg bg-white p-5 text-slate-600 dark:bg-slate-900">No cup winners have been archived for this season.</p> : <div className="grid gap-5 md:grid-cols-2 xl:grid-cols-3">{filteredCups.map(row=><article key={row.id} className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm dark:border-slate-700 dark:bg-slate-900">
        <h3 className="text-lg font-black text-slate-900 dark:text-white">{row.cup_name}</h3><p className="font-semibold text-slate-600 dark:text-slate-300">Season {row.season}</p>
        <dl className="mt-3 grid grid-cols-2 gap-2 text-sm"><dt className="font-bold">Winning Manager</dt><dd>{row.winner_manager_name || 'Not recorded'}</dd><dt className="font-bold">Club</dt><dd>{row.winner_club_name || 'Not recorded'}</dd></dl>
        <div className="mt-4 grid grid-cols-2 gap-3 border-t border-slate-200 pt-3 dark:border-slate-700">
          <div className="flex items-center gap-2"><img src={trophyImage(row.golden_glove_image_url)} alt="Golden Glove award" className="h-16 w-16 rounded object-contain" /><p className="text-xs"><strong>Golden Glove</strong><br />Most clean sheets<br />{row.golden_glove || 'Not recorded'}</p></div>
          <div className="flex items-center gap-2"><img src={trophyImage(row.golden_boot_image_url)} alt="Golden Boot award" className="h-16 w-16 rounded object-contain" /><p className="text-xs"><strong>Golden Boot</strong><br />Top goal scorer<br />{row.golden_boot || 'Not recorded'}</p></div>
        </div>
      </article>)}</div>}
    </section>}
  </article>;
}
