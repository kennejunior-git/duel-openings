import { getSession } from '@/lib/session';
import BracketBoard from '@/components/BracketBoard';
import Leaderboard from '@/components/Leaderboard';
export const dynamic = 'force-dynamic';
export default async function Page() {
  const s = await getSession();
  return <section className="page"><h1>Tableau</h1>{!s && <p className="msg">Mode visiteur · Classement et résultats en consultation libre.</p>}<Leaderboard /><BracketBoard /></section>;
}
