import { getSession } from '@/lib/session';
import DuelBoard from '@/components/DuelBoard';
export const dynamic = 'force-dynamic';
export default async function Page() {
  const s = await getSession();
  return <section className="page"><h1>Duel</h1>{!s && <p className="msg">Mode visiteur · Tu peux regarder les duels, mais pas voter ni liker.</p>}<DuelBoard canVote={!!s && s.role !== 'admin'} guest={!s} /></section>;
}
