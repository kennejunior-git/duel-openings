import { redirect } from 'next/navigation';
import Link from 'next/link';
import { Swords, Music, Users, KeyRound, BarChart3, Settings2, ChevronRight, Activity, SlidersHorizontal } from 'lucide-react';
import { getSession } from '@/lib/session';
import LogoutButton from '@/components/LogoutButton';

export const dynamic = 'force-dynamic';

const groups = [
  {
    title: 'Pilotage du tournoi',
    description: 'Les actions essentielles pour préparer et faire avancer les manches.',
    items: [
      ['/admin/tournoi', 'Gestion du tournoi', 'Créer une édition et configurer ses paramètres', Settings2, 'Configuration'],
      ['/admin/combats', 'Combats et votes', 'Lancer les manches, suivre les votes et clôturer', Swords, 'Action principale'],
      ['/admin/openings', 'Contrôle des openings', 'Écouter les envois et vérifier les fichiers', Music, 'Vérification'],
    ],
  },
  {
    title: 'Suivi et communauté',
    description: 'Surveiller les inscriptions, les contributions et les accès.',
    items: [
      ['/admin/progression', 'Progression', 'Voir les openings reçus et le travail du jury', Users, 'Suivi'],
      ['/admin/codes', 'Codes d’accès', 'Créer, copier et gérer les accès des membres', KeyRound, 'Membres'],
      ['/admin/statistiques', 'Statistiques', 'Consulter les chiffres généraux du tournoi', BarChart3, 'Vue globale'],
    ],
  },
] as const;

export default async function AdminHome() {
  const s = await getSession();
  if (!s) redirect('/login');
  if (s.role !== 'admin') redirect('/');

  return (
    <section className="page admin-dashboard">
      <header className="admin-welcome">
        <span className="admin-welcome-icon"><SlidersHorizontal size={22} /></span>
        <p className="hello">ESPACE ADMINISTRATEUR</p>
        <h1>Centre de contrôle</h1>
        <p className="muted">Retrouve les outils du tournoi, organisés par étape. Les actions de gestion restent accessibles en quelques secondes.</p>
      </header>

      <Link href="/admin/combats" className="admin-primary-action">
        <span className="admin-primary-icon"><Activity size={21} /></span>
        <span><small>ACCÈS RAPIDE</small><b>Suivre les combats et les votes</b><em>Ouvrir le tableau de pilotage</em></span>
        <ChevronRight size={20} />
      </Link>

      {groups.map((group) => (
        <section className="admin-group" key={group.title}>
          <div className="admin-group-heading">
            <div><h2>{group.title}</h2><p>{group.description}</p></div>
          </div>
          <div className="admin-links">
            {group.items.map(([href, title, desc, Icon, tag]) => (
              <Link key={href} href={href} className="stat admin-link">
                <span className="admin-link-icon"><Icon size={21} /></span>
                <span className="admin-link-copy"><b>{title}</b><p className="muted">{desc}</p><small>{tag}</small></span>
                <ChevronRight size={19} className="admin-link-arrow" />
              </Link>
            ))}
          </div>
        </section>
      ))}

      <footer className="admin-dashboard-footer"><LogoutButton /></footer>
    </section>
  );
}
