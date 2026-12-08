import { Bell } from 'lucide-react';
import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Badge from '../components/Badge.jsx';
import FixtureCard from '../components/FixtureCard.jsx';
import ProtectedRoute from '../components/ProtectedRoute.jsx';
import StandingsTable from '../components/StandingsTable.jsx';
import { useAuth } from '../context/AuthContext.jsx';
import { confirmScore, disputeScore, fetchMyFixtures, fetchStandings, fetchUserSquad } from '../lib/leagueApi.js';
import { clubAssignmentTopic } from '../lib/clubAssignments.js';
import { supabase } from '../lib/supabase.js';
import TrophyCabinet from '../components/TrophyCabinet.jsx';

function DashboardContent() {
  const { user, profile, loadProfile } = useAuth();
  const [fixtures, setFixtures] = useState([]);
  const [fixtureError, setFixtureError] = useState('');
  const [loadingFixtures, setLoadingFixtures] = useState(true);
  const [dashboardDataError, setDashboardDataError] = useState('');
  const [standing, setStanding] = useState(null);
  const [notice, setNotice] = useState('');
  const [userSquad, setUserSquad] = useState(null);
  const [loadingSquad, setLoadingSquad] = useState(true);
  const activeFixtures = fixtures
    .filter((fixture) => !['completed', 'cancelled'].includes(fixture.status))
    .slice(0, 5);
  const pendingForMe = useMemo(
    () => fixtures.filter((fixture) =>
      fixture.status === 'pending_confirmation'
      && (fixture.away_club_id && fixture.assignedClubId
        ? fixture.away_club_id === fixture.assignedClubId
        : fixture.away_player_id === user.id)),
    [fixtures, user.id],
  );

  async function load(profileData = profile) {
    const [fixtureResult, standingsResult, squadResult] = await Promise.allSettled([
      fetchMyFixtures(user.id),
      fetchStandings(profileData.division, profileData.league_name),
      fetchUserSquad(user.id),
    ]);

    if (fixtureResult.status === 'fulfilled') {
      setFixtures(fixtureResult.value);
      setFixtureError('');
    } else {
      setFixtureError(`Could not load fixtures: ${fixtureResult.reason?.message || 'Unknown error'}`);
    }
    setLoadingFixtures(false);

    const dataErrors = [];
    if (standingsResult.status === 'fulfilled') {
      const myIndex = standingsResult.value.findIndex((row) =>
        profileData.club_id
          ? row.club_id === profileData.club_id
          : row.player_id === user.id,
      );
      const row = standingsResult.value[myIndex] ?? null;
      setStanding(row ? { ...row, rank: myIndex + 1 } : null);
    } else {
      dataErrors.push(`standings: ${standingsResult.reason?.message || 'Unknown error'}`);
    }
    if (squadResult.status === 'fulfilled') {
      setUserSquad(squadResult.value);
    } else {
      dataErrors.push(`squad: ${squadResult.reason?.message || 'Unknown error'}`);
    }
    setDashboardDataError(dataErrors.length ? `Could not load ${dataErrors.join('; ')}.` : '');
    setLoadingSquad(false);
  }

  useEffect(() => {
    load();
    const channel = supabase
      .channel(`dashboard-${user.id}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'fixtures' }, load)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'standings' }, load)
      .subscribe();
    const assignmentChannel = profile?.league_name && profile?.division
      ? supabase
        .channel(clubAssignmentTopic(profile.league_name, profile.division), { config: { private: true } })
        .on('broadcast', { event: 'club_assignments_changed' }, async () => {
          const refreshedProfile = await loadProfile(user.id);
          if (!refreshedProfile) {
            setDashboardDataError('Could not reload your profile after a club assignment change.');
            return;
          }
          await load(refreshedProfile);
        })
        .subscribe()
      : null;
    return () => {
      supabase.removeChannel(channel);
      if (assignmentChannel) supabase.removeChannel(assignmentChannel);
    };
  }, [user.id, profile?.division, profile?.league_name, loadProfile]);

  async function withNotice(action, success) {
    try {
      await action();
      setNotice(success);
      await load();
    } catch (error) {
      setNotice(error.message);
    }
  }

  return (
    <div className="space-y-6">
      <section className="grid gap-4 lg:grid-cols-[1fr_2fr]">
        <div className="rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 p-5 shadow-lg dark:shadow-xl">
          <img src="/goalquest-logo.webp" alt="GoalQuest League logo" className="mb-4 h-28 w-full rounded-xl object-cover" />
          <p className="text-xs font-bold uppercase text-slate-500 dark:text-slate-400">Player profile</p>
          <h1 className="mt-1 text-2xl font-black text-slate-900 dark:text-white">{profile.manager_handle || profile.gamertag || profile.full_name}</h1>
          <p className="mt-1 text-sm font-semibold text-slate-600 dark:text-slate-400">{profile.team_name || profile.custom_team_name || profile.squad_name || 'Unassigned'}</p>
          <span className="mt-2 inline-flex rounded-full bg-emerald-100 dark:bg-emerald-500/10 px-2 py-1 text-xs font-black text-emerald-800 dark:text-emerald-400">Verified league profile</span>
          <div className="mt-4 grid grid-cols-2 gap-3 text-sm">
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Division</span><div className="mt-1"><Badge tone={profile.division}>{profile.division}</Badge></div></div>
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Rank</span><p className="mt-1 font-black text-slate-900 dark:text-white">#{standing ? standing.rank ?? '-' : '-'}</p></div>
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Penalty Points</span><p className="mt-1 font-black text-slate-900 dark:text-white">{standing?.penalty_points ?? 0}</p></div>
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Form</span><p className="mt-1 font-black text-slate-900 dark:text-white">{standing?.form || '-'}</p></div>
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Record</span><p className="mt-1 font-black text-slate-900 dark:text-white">{standing ? `${standing.won}W · ${standing.draw}D · ${standing.lost}L` : '-'}</p></div>
            <div><span className="font-bold text-slate-500 dark:text-slate-400">Squad Size</span><p className="mt-1 font-black text-slate-900 dark:text-white">{userSquad ? userSquad.length : 'Not registered'}</p></div>
          </div>
        </div>
        <div className="rounded-xl border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 p-5 shadow-lg dark:shadow-xl">
          <div className="flex items-center justify-between gap-3">
            <h2 className="text-xl font-black text-slate-900 dark:text-white">Active fixtures</h2>
            {pendingForMe.length > 0 && <span className="inline-flex items-center gap-2 rounded bg-blue-100 dark:bg-blue-500/10 px-3 py-1 text-sm font-bold text-blue-800 dark:text-blue-400"><Bell className="h-4 w-4" /> Score awaiting you</span>}
          </div>
          {notice && <div className="mt-4 rounded border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800/50 px-3 py-2 text-sm font-semibold text-slate-800 dark:text-slate-300">{notice}</div>}
          {dashboardDataError && <div role="alert" className="mt-4 rounded border border-amber-200 dark:border-amber-700 bg-amber-50 dark:bg-amber-900/20 px-3 py-2 text-sm font-semibold text-amber-900 dark:text-amber-200">{dashboardDataError}</div>}
          {fixtureError && <div role="alert" className="mt-4 rounded border border-rose-200 dark:border-rose-700 bg-rose-50 dark:bg-rose-900/20 px-3 py-2 text-sm font-semibold text-rose-900 dark:text-rose-200">{fixtureError}</div>}
          <div className="mt-4 grid gap-4">
            {activeFixtures.map((fixture) => (
              <FixtureCard
                key={fixture.id}
                fixture={fixture}
                userId={user.id}
                onConfirmScore={(id) => withNotice(() => confirmScore(id), 'Score confirmed and standings recalculated.')}
                onDisputeScore={(id, reason) => withNotice(() => disputeScore(id, reason), 'Match disputed. Admin has been alerted in the dispute desk.')}
              />
            ))}
            {loadingFixtures && <p className="py-8 text-center text-slate-500 dark:text-slate-400">Loading fixtures…</p>}
            {!loadingFixtures && !fixtureError && activeFixtures.length === 0 && <p className="py-8 text-center text-slate-500 dark:text-slate-400">No active fixtures yet.</p>}
          </div>
        </div>
      </section>
      <section>
        <h2 className="mb-3 text-xl font-black text-slate-900 dark:text-white">Live standings</h2>
        <div className="overflow-x-auto w-full">
          <StandingsTable division={profile.division} league={profile.league_name} />
        </div>
      </section>
      <section className="space-y-3">
        <div className="flex flex-wrap items-end justify-between gap-3"><div><h2 className="text-xl font-black text-slate-900 dark:text-white">My Trophy Cabinet</h2><p className="text-sm text-slate-600 dark:text-slate-400">Awards recorded for your manager account.</p></div>{profile.club_id && <Link to={`/clubs/${profile.club_id}/trophies`} className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-bold dark:border-slate-600">View club cabinet</Link>}</div>
        <TrophyCabinet managerId={user.id} managerName={profile.manager_handle || profile.gamertag || profile.full_name} />
      </section>
    </div>
  );
}

export default function DashboardPage() {
  return <ProtectedRoute><DashboardContent /></ProtectedRoute>;
}
