import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';

export async function GET() {
  const s = await getSession();
  if (!s) return Response.json({ error: 'Session expirée.' }, { status: 401 });
  try {
    const counts = await rpc('app_duel_vote_counts', { p_code_id: s.id });
    return Response.json(counts, { headers: { 'Cache-Control': 'no-store' } });
  } catch {
    return Response.json({ error: 'Impossible de charger les compteurs de votes.' }, { status: 400 });
  }
}
