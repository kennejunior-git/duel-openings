import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
async function adminId() { const s = await getSession(); return s?.role === 'admin' ? s.id : null; }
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
  } catch { return Response.json({ error: b.action === 'start' ? "Lancement bloqué : chaque participant doit avoir envoyé son opening n°1, l'effectif doit être pair (2 minimum) et le jury doit compter un nombre impair de membres actifs. Les openings n°2 et n°3 ne sont pas requis pour les qualifications." : b.action === 'close' ? "Clôture bloquée : vérifie la fin du temps de vote, les votes du jury et le départage des égalités." : 'Action impossible. Vérifie le tournoi.' }, { status: 400 }); }
  return Response.json({ error: 'Action inconnue.' }, { status: 400 });
}
