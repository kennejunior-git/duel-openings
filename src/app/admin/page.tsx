import { redirect } from 'next/navigation';
import Link from 'next/link';
import { getSession } from '@/lib/session';
import LogoutButton from '@/components/LogoutButton';
export const dynamic='force-dynamic';
const items=[['/admin/tournoi','Gestion du tournoi','Créer et configurer les éditions'],['/admin/combats','Combats et votes','Lancer, suivre et clôturer les manches'],['/admin/openings','Contrôle des openings','Écouter les envois et repérer les fichiers identiques'],['/admin/progression','Progression','Suivre les participants et le jury'],['/admin/codes','Codes d’accès','Générer et gérer les codes'],['/admin/statistiques','Statistiques','Consulter les statistiques administrateur']];
export default async function AdminHome(){const s=await getSession();if(!s)redirect('/login');if(s.role!=='admin')redirect('/');return <section className="page"><p className="hello">Espace administrateur</p><h1>Administration</h1><p className="muted">Choisis directement la rubrique à gérer.</p><div style={{display:'grid',gap:10,marginTop:20}}>{items.map(([href,title,desc])=><Link key={href} href={href} className="stat" style={{display:'block',textDecoration:'none',color:'var(--paper)',padding:16}}><b style={{fontSize:17}}>{title}</b><p className="muted small" style={{margin:'4px 0 0'}}>{desc}</p></Link>)}</div><div style={{marginTop:18}}><LogoutButton/></div></section>}
