import { redirect } from 'next/navigation';
import Link from 'next/link';
import { ShieldCheck, ChevronRight } from 'lucide-react';
import { getSession } from '@/lib/session';
import { rpc } from '@/lib/db';
import LogoutButton from '@/components/LogoutButton';
import ChangePasswordForm from '@/components/ChangePasswordForm';
import ProfilePhoto from '@/components/ProfilePhoto';

export const dynamic = 'force-dynamic';

const LABEL: Record<string, string> = {
  admin: 'Administrateur',
  participant: 'Participant',
  voter: 'Votant',
  jury: 'Jury'
};

export default async function Profil() {
  const s = await getSession();
  if (!s) redirect('/login');

  const canUsePhoto = ['participant', 'admin', 'jury'].includes(s.role);
  const avatarUrl = canUsePhoto
    ? await rpc<string | null>('app_get_avatar_url', { p_id: s.id }).catch(() => null)
    : null;

  return (
    <section className="page">
      <p className="hello">MON ESPACE</p>
      <h1>Profil</h1>
      <section className="profile-card">
        <div className="profile-avatar">
          {avatarUrl ? <img src={avatarUrl} alt={`Photo de profil de ${s.pseudo}`} /> : s.pseudo.slice(0, 1).toUpperCase()}
        </div>
        <h2 style={{ margin: '0 0 8px', font: '700 1.45rem var(--f-display)', overflowWrap: 'anywhere' }}>{s.pseudo}</h2>
        <span className="profile-role">
          <ShieldCheck size={14} style={{ verticalAlign: '-2px', marginRight: 5 }} />
          {LABEL[s.role]}
        </span>
      </section>

      {s.role === 'admin' && (
        <Link href="/admin" className="stat admin-link" style={{ marginBottom: 18 }}>
          <span className="admin-link-icon"><ShieldCheck size={20} /></span>
          <span className="admin-link-copy">
            <b>Espace administration</b>
            <p className="muted">Accéder aux outils de gestion</p>
          </span>
          <ChevronRight size={18} className="admin-link-arrow" />
        </Link>
      )}

      {canUsePhoto && <ProfilePhoto initialUrl={avatarUrl} pseudo={s.pseudo} />}
      {s.role === 'participant' && <ChangePasswordForm />}

      <p className="muted" style={{ fontSize: '.85rem', marginBottom: 10 }}>
        Session active avec le rôle {LABEL[s.role]?.toLowerCase()}.
      </p>
      <LogoutButton />
    </section>
  );
}
