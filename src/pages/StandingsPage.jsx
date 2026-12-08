import StandingsBrowser from '../components/StandingsBrowser.jsx';

function StandingsContent() {
  return (
    <section className="space-y-6">
      <div>
        <h1 className="text-3xl font-black text-slate-900 dark:text-white">Standings</h1>
        <p className="mt-1 text-sm font-semibold text-slate-600 dark:text-slate-400">
          Every configured club is listed for the selected competition, league, division, and season.
        </p>
      </div>
      <StandingsBrowser />
    </section>
  );
}

export default function StandingsPage() {
  return <StandingsContent />;
}
