import { redirect } from 'next/navigation';
import Link from 'next/link';
import { Swords, Music, Users, KeyRound, ChartNoAxesCombined, Settings2, ChevronRight } from 'lucide-react';
import { getSession } from '@/lib/session';
import LogoutButton from '@/components/LogoutButton';
export const dynamic = 'force-dynamic';
const items = [
  ['/admin/tournoi','Gestion du tournoi','Créer et configurer les éditions',Settings2],
  ['/admin/combats','Combats et votes','Lancer, suivre et clôturer les manches',Swords],
  ['/admin/openings','Contrôle des openings','Écouter les envois et repérer les fichiers identiques',Music],
  ['/admin/progression','Progression','Suivre les participants et le jury',Users],
  ['/admin/codes','Codes d’accès','Générer et gérer les codes',KeyRound],
  ['/admin/statistiques','Statistiques','Consulter les statistiques administrateur',ChartNoAxesCombined],
] as const;
export default async function AdminHome() {
  const s = await getSession();
  if (!s) redirect('/login');
  if (s.role !== 'admin') redirect('/');
  return <section className="page"><p className="hello">ESPACE ADMINISTRATEUR</p><h1>Administration</h1><p className="muted">Tous les outils de gestion du tournoi sont regroupés ici.</p><div className="admin-links">{items.map(([href,title,desc,Icon])=><Link key={href} href={href} className="stat admin-link"><span className="admin-link-icon"><Icon size={21}/></span><span className="admin-link-copy"><b>{title}</b><p className="muted">{desc}</p></span><ChevronRight size={19} className="admin-link-arrow"/></Link>)}</div><div style={{marginTop:22}}><LogoutButton/></div></section>;
}
