'use client';
import { useCallback, useEffect, useState } from 'react';
import './leaderboard.css';

type Person = { rank: number; pseudo: string; total: number; tournaments: number; wins: number; me: boolean; avatar_url?: string | null };
export default function Leaderboard() {
  const [rows, setRows] = useState<Person[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [refreshing, setRefreshing] = useState(false);
  const load = useCallback(async () => {
    setRefreshing(true);
    try {
      const r = await fetch('/api/leaderboard', { cache: 'no-store' });
      if (!r.ok) throw new Error('Classement indisponible pour le moment.');
      const data = await r.json();
      setRows(Array.isArray(data) ? data : []);
      setError('');
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Impossible de charger le classement.');
    } finally { setLoading(false); setRefreshing(false); }
  }, []);
  useEffect(() => { load(); }, [load]);

  return (
    <section className="leaderboard" aria-labelledby="leaderboard-title">
      <header className="leaderboard-head">
        <div><span className="eyebrow">PALMARÈS GLOBAL</span><h2 id="leaderboard-title">Classement des champions</h2></div>
        <span className="leaderboard-live">Actualisation manuelle</span>
      </header>
      <button type="button" className="ghost" onClick={load} disabled={refreshing}>{refreshing ? 'Actualisation…' : 'Actualiser le classement'}</button>
      {loading && <p className="muted">Chargement du classement…</p>}
      {!loading && error && <div className="leaderboard-empty" role="alert"><p>{error}</p><button type="button" className="ghost" onClick={load}>Réessayer</button></div>}
      {!loading && !error && rows.length === 0 && (
        <div className="leaderboard-empty"><span className="leaderboard-empty-icon">🏆</span><b>Le podium attend son premier champion</b><p>Les points apparaîtront ici à la fin du premier tournoi.</p></div>
      )}
      {!loading && !error && rows.length > 0 && <>
        <div className="podium">
          {rows.slice(0, 3).map((p, index) => <article key={p.pseudo} className={`podium-card place-${index + 1}${p.me ? ' is-me' : ''}`}>
            <span className="podium-photo">{p.avatar_url ? <img src={p.avatar_url} alt="" /> : p.pseudo.slice(0,1).toUpperCase()}</span><span className="podium-medal">{index === 0 ? '👑' : index === 1 ? '🥈' : '🥉'}</span>
            <span className="podium-rank">{p.rank}{p.rank === 1 ? 'ER' : 'E'}</span>
            <b className="podium-name">{p.pseudo}{p.me && <small>TOI</small>}</b>
            <strong>{p.total.toLocaleString('fr-FR')} <small>pts</small></strong>
            <span className="podium-meta">{p.wins} combat{p.wins > 1 ? 's' : ''} gagné{p.wins > 1 ? 's' : ''}</span>
          </article>)}
        </div>
        <div className="leaderboard-list" role="list" aria-label="Classement complet">
          {rows.map(p => <article key={p.pseudo} className={`leaderboard-row${p.me ? ' is-me' : ''}`} role="listitem">
            <span className="leaderboard-position">{String(p.rank).padStart(2, '0')}</span>
            <div className="leaderboard-player"><span className="leaderboard-photo">{p.avatar_url ? <img src={p.avatar_url} alt="" /> : p.pseudo.slice(0,1).toUpperCase()}</span><div className="leaderboard-player-copy"><b>{p.pseudo}</b>{p.me && <span>Ton profil</span>}<small>{p.tournaments} tournoi{p.tournaments > 1 ? 's' : ''} · {p.wins} combat{p.wins > 1 ? 's' : ''} gagné{p.wins > 1 ? 's' : ''}</small></div></div>
            <strong>{p.total.toLocaleString('fr-FR')} <small>pts</small></strong>
          </article>)}
        </div>
      </>}
    </section>
  );
}
