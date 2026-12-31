import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';

export async function GET() {
  const s = await getSession();
  try {
    const counts = await rpc(s ? 'app_duel_vote_counts' : 'app_public_duel_vote_counts', s ? { p_code_id: s.id } : {});
    return Response.json(counts, { headers: { 'Cache-Control': 'no-store' } });
  } catch {
    return Response.json({ error: 'Impossible de charger les compteurs de votes.' }, { status: 400 });
  }
}
