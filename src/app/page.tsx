import Link from 'next/link';
import { Swords, Music, Trophy, LayoutDashboard, ChevronRight, Award } from 'lucide-react';
import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
import Countdown from '@/components/Countdown';
export const dynamic = 'force-dynamic';
const STATUS: Record<string, string> = { upload: 'Inscriptions et envois ouverts', live: 'Tournoi en cours' };
const money = (n: number) => `${Number(n || 0).toLocaleString('fr-FR')} FCFA`;
export default async function Home() {
  const s = await getSession();
  const t = await rpc<{ name: string; starts_at: string; status: string; jury_enabled: boolean; prize_first: number; prize_second: number; prize_third: number } | null>('app_home');
  const hasPrizes = !!t && (t.prize_first > 0 || t.prize_second > 0 || t.prize_third > 0);
  const avatarUrl = s && ['participant', 'admin', 'jury'].includes(s.role)
    ? await rpc<string | null>('app_get_avatar_url', { p_id: s.id }).catch(() => null)
    : null;
  const shortcuts = [
    { href: '/duel', label: 'Voir les duels', Icon: Swords },
    ...(s?.role === 'participant' ? [{ href: '/openings', label: 'Mes openings', Icon: Music }] : []),
    { href: '/tableau', label: 'Classement', Icon: Trophy },
    ...(s?.role === 'admin' ? [{ href: '/admin', label: 'Administration', Icon: LayoutDashboard }] : []),
  ];
  return (
    <section className="page">
      <div className="home-welcome">
        {s ? (
          <div className="home-user-corner">
            <div className="home-user-copy"><span className="eyebrow">ESPACE PERSONNEL</span><h1>{s.pseudo}</h1></div>
            <div className="home-user-avatar">{avatarUrl ? <img src={avatarUrl} alt={`Photo de ${s.pseudo}`} /> : s.pseudo.slice(0, 1).toUpperCase()}</div>
          </div>
        ) : (
          <><p className="hello">DUEL OPENINGS</p><h1>Suivre le tournoi</h1><p className="muted">Découvre le classement et regarde les duels en direct. La visite est libre et sans inscription.</p></>
        )}
      </div>
      {!s && <p className="msg" style={{marginTop:12}}>Mode visiteur · Consultation uniquement</p>}
      {t ? (<>
        <section className="home-tournament"><span className="eyebrow">TOURNOI EN VEDETTE</span><h2>{t.name}</h2>
          <p className="hello">{STATUS[t.status] ?? t.status}{t.jury_enabled ? ' · Jury activé' : ''}</p>
          <p className="muted">Début le {new Date(t.starts_at).toLocaleString('fr-FR', { dateStyle: 'full', timeStyle: 'short' })}</p>
          <Countdown to={new Date(t.starts_at).toISOString()} status={t.status as 'upload' | 'live'} />
        </section>
        {hasPrizes && (
          <section className="public-prizes" aria-label="Récompenses du tournoi">
            <div className="public-prizes-head"><span className="prize-heading-icon"><Award size={21} strokeWidth={1.8} /></span><div><h2>Récompenses</h2><p>Dotation officielle du tournoi</p></div></div>
            <div className="public-prize-grid">
              {t.prize_first > 0 && <div className="public-prize first"><span>1re place</span><strong>{money(t.prize_first)}</strong></div>}
              {t.prize_second > 0 && <div className="public-prize second"><span>2e place</span><strong>{money(t.prize_second)}</strong></div>}
              {t.prize_third > 0 && <div className="public-prize third"><span>3e place</span><strong>{money(t.prize_third)}</strong></div>}
            </div>
          </section>
        )}
      </>) : (
        <section className="home-tournament"><span className="eyebrow">PROCHAINE ÉDITION</span><h2>Pas de tournoi pour l'instant</h2><p className="muted">L'administrateur annoncera le prochain ici.</p></section>
      )}
      <section className="home-shortcuts"><div className="section-heading"><span className="eyebrow">ACCÈS RAPIDE</span><h2>Que souhaites-tu faire ?</h2></div><div className="home-actions">{shortcuts.map(({ href, label, Icon }) => <Link className="home-action" href={href} key={href}><span className="home-action-icon"><Icon size={20} /></span><span>{label}</span><ChevronRight size={17} className="home-action-arrow" /></Link>)}</div></section>
    </section>
  );
}
