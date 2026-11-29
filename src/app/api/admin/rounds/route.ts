import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
async function adminId() { const s = await getSession(); return s?.role === 'admin' ? s.id : null; }
function databaseError(e: unknown) {
  const message = e instanceof Error ? e.message : '';
  const start = message.indexOf('{');
  if (start >= 0) {
    try { const parsed = JSON.parse(message.slice(start)); if (typeof parsed.message === 'string') return parsed.message; } catch {}
  }
  return '';
}
export async function GET() {
  const id = await adminId(); if (!id) return Response.json({}, { status: 403 });
  return Response.json(await rpc('app_admin_round_info', { p_admin_id: id }));
}
export async function POST(req: Request) {
  const id = await adminId(); if (!id) return Response.json({}, { status: 403 });
  const b = await req.json();
  try {
    if (b.action === 'start') return Response.json({ ok: true, ...(await rpc<any>('app_admin_start_round', { p_admin_id: id, p_minutes: Number(b.minutes) || 15 })) });
    if (b.action === 'close') return Response.json({ ok: true, ...(await rpc<any>('app_admin_close_round', { p_admin_id: id })) });
    if (b.action === 'reset') return Response.json({ ok: true, ...(await rpc<any>('app_admin_reset_rounds', { p_admin_id: id })) });
  } catch (e) {
    const detail = databaseError(e);
    console.error('Gestion des combats impossible:', e);
    return Response.json({
      error: detail || (b.action === 'start'
        ? 'Impossible de lancer ce tour. Vérifie le nombre de participants, les openings requis et la configuration du jury.'
        : b.action === 'close'
          ? 'Impossible de clôturer ce tour. Vérifie la fin du temps de vote et les votes du jury.'
          : 'Impossible de réinitialiser les combats.')
    }, { status: 400 });
  }
  return Response.json({ error: 'Action inconnue.' }, { status: 400 });
}
