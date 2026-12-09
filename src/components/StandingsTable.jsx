import { useEffect, useState } from 'react';
import { fetchStandings } from '../lib/leagueApi.js';
import { supabase } from '../lib/supabase.js';
import Spinner from './Spinner.jsx';

const STAT_COLUMNS = [
  { label: 'PTS', value: row => row.points ?? 0, emphasized: true },
  { label: 'GD', value: row => row.goal_difference ?? 0 },
  { label: 'P', value: row => row.played ?? 0 },
  { label: 'W', value: row => row.won ?? 0 },
  { label: 'D', value: row => row.draw ?? 0 },
  { label: 'L', value: row => row.lost ?? 0 },
  { label: 'GF', value: row => row.goals_for ?? 0 },
  { label: 'GA', value: row => row.goals_against ?? 0 },
  { label: 'PP', value: row => row.penalty_points ?? 0 },
  { label: 'Form', value: row => row.form || '—' },
];

export default function StandingsTable({ division, league, season }) {
  const [rows, setRows] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  useEffect(() => {
    let mounted = true;

    async function load() {
      setLoading(true);
      setLoadError('');
      try {
        const data = await fetchStandings({ division, league, season });
        if (mounted) setRows(data);
      } catch (error) {
        if (mounted) setLoadError(error instanceof Error ? error.message : 'Unknown error');
      } finally {
        if (mounted) setLoading(false);
      }
    }

    load();

    const channel = supabase
      .channel(`standings-${league || 'all'}-${division || 'all'}-${season || 'current'}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'standings' }, load)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'league_clubs' }, load)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'season_club_assignments' }, load)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'profiles' }, load)
      .subscribe();

    return () => {
      mounted = false;
      supabase.removeChannel(channel);
    };
  }, [division, league, season]);

  if (loading) return <Spinner label="Loading live standings" />;
  if (loadError) {
    return (
      <p role="alert" className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm font-semibold text-rose-800 dark:border-rose-500/30 dark:bg-rose-500/10 dark:text-rose-300">
        Could not load standings: {loadError}. Check your Supabase connection and verify the latest migration is applied.
      </p>
    );
  }

  const activeCompetition = [league, division, season].filter(value => value !== undefined && value !== null && value !== '').join(' · ');

  return (
    <section aria-label="League standings" className="space-y-2">
      <h2 className="text-sm font-black text-slate-700 dark:text-slate-200">
        {activeCompetition || 'All competitions'}
      </h2>
      <div className="w-full rounded-xl border border-slate-200 bg-white shadow-lg dark:border-slate-700 dark:bg-slate-900">
        <div className="w-full overflow-x-auto rounded-xl">
          <table className="w-full min-w-[780px] border-separate border-spacing-0 text-sm">
            <thead className="sticky top-0 z-20 bg-slate-900 text-white dark:bg-slate-800">
              <tr>
                <th scope="col" className="sticky left-0 z-30 w-64 min-w-64 bg-slate-900 px-3 py-3 text-left font-bold dark:bg-slate-800">
                  # / Club &amp; Manager
                </th>
                {STAT_COLUMNS.map(column => (
                  <th key={column.label} scope="col" className={`whitespace-nowrap px-3 py-3 text-center font-bold ${column.emphasized ? 'text-amber-300' : ''}`}>
                    {column.label}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((row, index) => {
                const position = index + 1;
                const clubName = row.club_name || row.team_name || 'Unassigned club';
                const managerName = row.manager_name || row.player_name || 'Manager unassigned';
                return (
                  <tr key={row.club_id ?? row.id ?? index} className="group">
                    <th scope="row" className="sticky left-0 z-10 w-64 min-w-64 border-b border-slate-200 bg-white px-3 py-2.5 text-left align-middle dark:border-slate-700 dark:bg-slate-900">
                      <div className="flex items-center gap-2.5">
                        <span className={`inline-flex h-7 w-7 shrink-0 items-center justify-center rounded-full text-xs font-black ${position <= 3 ? 'bg-emerald-600 text-white' : 'bg-slate-200 text-slate-800 dark:bg-slate-700 dark:text-white'}`}>
                          {position}
                        </span>
                        <span className="min-w-0">
                          <span className="block break-words font-black leading-5 text-slate-900 group-hover:text-pitch dark:text-white">{clubName}</span>
                          <span className="block break-words text-xs font-medium leading-4 text-slate-500 dark:text-slate-400">{managerName}</span>
                        </span>
                      </div>
                    </th>
                    {STAT_COLUMNS.map(column => (
                      <td key={column.label} className={`whitespace-nowrap border-b border-slate-200 px-3 py-2.5 text-center dark:border-slate-700 ${column.emphasized ? 'font-black text-pitch' : 'font-semibold text-slate-700 dark:text-slate-300'}`}>
                        {column.value(row)}
                      </td>
                    ))}
                  </tr>
                );
              })}
              {rows.length === 0 && (
                <tr>
                  <td colSpan={STAT_COLUMNS.length + 1} className="px-3 py-8 text-center text-slate-500 dark:text-slate-400">
                    No configured clubs match these standings filters.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </div>
    </section>
  );
}
