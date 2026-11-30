import { redirect } from 'next/navigation';
import Link from 'next/link';
import { getSession } from '@/lib/session';
import LogoutButton from '@/components/LogoutButton';
export const dynamic = 'force-dynamic';
const LABEL: Record<string, string> = { admin: 'Administrateur', participant: 'Participant', voter: 'Votant', jury: 'Jury' };
export default async function Profil() {
  const s = await getSession();
  if (!s) redirect('/login');
  return (
    <section className="page">
      <h1>{s.pseudo}</h1>
      <p className="muted">{LABEL[s.role]}</p>
      {s.role === 'admin' && <Link href="/admin" className="stat" style={{display:'block',textDecoration:'none',color:'var(--paper)',marginBottom:16}}>Ouvrir l'espace administration →</Link>}
      <LogoutButton />
    </section>
  );
}
