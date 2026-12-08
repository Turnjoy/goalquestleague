import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import TrophyCabinet from '../components/TrophyCabinet.jsx';
import { useAuth } from '../context/AuthContext.jsx';
import { supabase } from '../lib/supabase.js';

export default function ClubTrophiesPage() {
  const { clubId } = useParams();
  const { user, profile } = useAuth();
  const [club, setClub] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => {
    let active = true;
    supabase.from('league_clubs').select('id, club_name, league_name, division').eq('id', clubId).maybeSingle()
      .then(({ data, error: resultError }) => {
        if (!active) return;
        if (resultError) setError(resultError.message);
        setClub(data);
      });
    return () => { active = false; };
  }, [clubId]);
  const managerCanDownload = Boolean(user && profile?.club_id === clubId && profile?.status === 'active' && profile?.is_approved);
  return <section className="space-y-5 py-4">
    <header><h1 className="text-3xl font-black text-slate-900 dark:text-white">Club Trophy Cabinet</h1>{club && <p className="mt-1 text-slate-600 dark:text-slate-300">{club.club_name} · {club.league_name} · {club.division}</p>}</header>
    {error && <p role="alert" className="text-rose-600">{error}</p>}
    {club && <TrophyCabinet mode="club" clubId={clubId} managerId={user?.id} managerName={profile?.manager_handle || profile?.gamertag || profile?.full_name} authorizedClubManager={managerCanDownload} />}
  </section>;
}
