import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export const dynamic = 'force-dynamic';
export async function GET() {
  const s = await getSession();
  if (s?.role !== 'admin') return Response.json({ error: 'Accès réservé à l’administration.' }, { status: 403 });
  try {
    const data = await rpc<any>('app_admin_opening_library', { p_admin_id: s.id });
    return Response.json({ ...data, publicBase: `${process.env.SUPABASE_URL}/storage/v1/object/public/openings` });
  } catch (e) {
    console.error('Bibliothèque des openings:', e);
    return Response.json({ error: 'Impossible de charger les openings.' }, { status: 500 });
  }
}
