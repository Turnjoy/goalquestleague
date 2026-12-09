import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase.js';
import TrophyCanvas from './TrophyCanvas.jsx';

function imageUrl(path) {
  const objectPath = String(path || '').replace(/^trophy-cups\//, '');
  return `${supabase.storage.from('trophy-cups').getPublicUrl(objectPath).data.publicUrl}?v=20261209-special-art-v2`;
}

export default function TrophyCabinet({ managerId, clubId, managerName, mode = 'personal', authorizedClubManager = false }) {
  const [awards, setAwards] = useState([]);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    let mounted = true;
    async function load() {
      setLoading(true); setError('');
      let query = supabase.from('trophy_awards')
        .select('id, trophy_tier_id, club_id, manager_id, season, award_type')
        .order('season', { ascending: false });
      if (mode === 'club') query = query.eq('club_id', clubId);
      else if (mode === 'personal') query = query.eq('manager_id', managerId).eq('award_type', 'personal');
      const { data, error: awardError } = await query;
      if (awardError) throw awardError;
      const ids = [...new Set((data || []).map(item => item.trophy_tier_id))];
      const { data: tiers, error: tierError } = ids.length
        ? await supabase.from('trophy_tiers').select('id, league_name, division_name, base_image_url').in('id', ids)
        : { data: [], error: null };
      if (tierError) throw tierError;
      const clubs = [...new Set((data || []).map(item => item.club_id).filter(Boolean))];
      const { data: clubRows, error: clubError } = clubs.length
        ? await supabase.from('league_clubs').select('id, club_name').in('id', clubs)
        : { data: [], error: null };
      if (clubError) throw clubError;
      if (mounted) {
        const tierById = new Map((tiers || []).map(item => [item.id, item]));
        const clubById = new Map((clubRows || []).map(item => [item.id, item.club_name]));
        setAwards((data || []).map(item => ({ ...item, tier: tierById.get(item.trophy_tier_id), club_name: clubById.get(item.club_id) }))
          .filter(item => item.tier));
      }
    }
    load().catch(reason => mounted && setError(reason.message || 'Could not load trophies.'))
      .finally(() => mounted && setLoading(false));
    return () => { mounted = false; };
  }, [clubId, managerId, mode]);

  if (loading) return <p className="text-sm text-slate-500">Loading trophy cabinet…</p>;
  if (error) return <p role="alert" className="text-sm font-semibold text-rose-600">{error}</p>;
  if (!awards.length) return <p className="text-sm text-slate-500">No trophies have been awarded here yet.</p>;
  return <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">{awards.map(award => {
    const isWinner = award.manager_id === managerId;
    const canDownload = isWinner || (mode === 'club' && authorizedClubManager);
    const canvasManager = isWinner || authorizedClubManager ? managerName : 'Award winner';
    return <article key={award.id} className="rounded-xl border border-slate-200 bg-white p-3 shadow dark:border-slate-700 dark:bg-slate-900">
      <TrophyCanvas imageUrl={imageUrl(award.tier.base_image_url)} league={award.tier.league_name} division={award.tier.division_name}
        club={award.club_name} manager={canvasManager} season={award.season} canDownload={canDownload} />
      <p className="mt-2 text-center text-xs font-bold text-slate-600 dark:text-slate-300">Season {award.season} · {award.award_type === 'personal' ? 'Manager award' : 'Club award'}</p>
    </article>;
  })}</div>;
}
