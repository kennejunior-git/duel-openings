import { redirect } from 'next/navigation';
import Link from 'next/link';
import { ShieldCheck, ChevronRight } from 'lucide-react';
import { getSession } from '@/lib/session';
import LogoutButton from '@/components/LogoutButton';
import ChangePasswordForm from '@/components/ChangePasswordForm';
import ProfilePhoto from '@/components/ProfilePhoto';
export const dynamic = 'force-dynamic';
const LABEL: Record<string, string> = { admin: 'Administrateur', participant: 'Participant', voter: 'Votant', jury: 'Jury' };
export default async function Profil() {
  const s = await getSession();
  if (!s) redirect('/login');
  let avatarUrl: string | null = null;
  if (s.role === 'participant') {
    const response = await fetch(`${process.env.SUPABASE_URL}/rest/v1/codes?id=eq.${s.id}&select=avatar_url`, { headers: { apikey: process.env.SUPABASE_KEY!, Authorization: `Bearer ${process.env.SUPABASE_KEY}` }, cache: 'no-store' });
    if (response.ok) { const rows = await response.json(); avatarUrl = rows?.[0]?.avatar_url ?? null; }
  }
  return <section className="page"><p className="hello">MON ESPACE</p><h1>Profil</h1><section className="profile-card"><div className="profile-avatar">{s.pseudo.slice(0,1).toUpperCase()}</div><h2 style={{margin:'0 0 8px',font:'700 1.45rem var(--f-display)',overflowWrap:'anywhere'}}>{s.pseudo}</h2><span className="profile-role"><ShieldCheck size={14} style={{verticalAlign:'-2px',marginRight:5}}/>{LABEL[s.role]}</span></section>{s.role === 'admin' && <Link href="/admin" className="stat admin-link" style={{marginBottom:18}}><span className="admin-link-icon"><ShieldCheck size={20}/></span><span className="admin-link-copy"><b>Espace administration</b><p className="muted">Accéder aux outils de gestion</p></span><ChevronRight size={18} className="admin-link-arrow"/></Link>}{s.role === 'participant' && <><ProfilePhoto initialUrl={avatarUrl} pseudo={s.pseudo}/><ChangePasswordForm/></>}<p className="muted" style={{fontSize:'.85rem',marginBottom:10}}>Session active avec le rôle {LABEL[s.role]?.toLowerCase()}.</p><LogoutButton/></section>;
}
