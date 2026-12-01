import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export const dynamic = 'force-dynamic';
const base = process.env.SUPABASE_URL!;
const key = process.env.SUPABASE_ANON_JWT!;
const AUDIO:Record<string,string>={mp3:'audio/mpeg',aac:'audio/aac',ogg:'audio/ogg',m4a:'audio/mp4'};
const no = () => Response.json({ error: 'Accès refusé.' }, { status: 403 });
const fail = (m = 'Action refusée (envoi fermé ou données invalides).',status=400) => Response.json({ error: m }, { status });
async function me() { const s = await getSession(); return s?.role === 'participant' ? s.id : null; }
export async function GET() {
  const id = await me(); if (!id) return no();
  try {
    const d = await rpc<any>('app_my_entries', { p_code_id: id });
    return Response.json({ ...d, publicBase: `${base}/storage/v1/object/public/openings` });
  } catch { return fail('Impossible de charger tes openings.',500); }
}
export async function POST(req: Request) {
  const id = await me(); if (!id) return no();
  try {
    const action = req.headers.get('x-opening-action');
    if (action === 'upload') {
      const mime = (req.headers.get('content-type') || '').toLowerCase();
      const filename = decodeURIComponent(req.headers.get('x-opening-filename') || '');
      const ext = filename.toLowerCase().split('.').pop() || '';
      if (!Object.prototype.hasOwnProperty.call(AUDIO, ext) || mime !== AUDIO[ext]) return fail('Format audio refusé.');
      const bytes = await req.arrayBuffer();
      if (bytes.byteLength < 1 || bytes.byteLength > 3_500_000) return fail('Fichier trop volumineux. Maximum 3,5 Mo.');
      const position = Number(req.headers.get('x-opening-position'));
      const title = decodeURIComponent(req.headers.get('x-opening-title') || '').trim();
      const duration = Number(req.headers.get('x-opening-duration'));
      if (!Number.isInteger(position) || position < 1 || position > 3 || title.length < 2 || title.length > 80 || !Number.isFinite(duration) || duration < 1 || duration > 150) return fail('Titre, numéro ou durée invalide. Maximum 2 min 30.');
      const path = await rpc<string>('app_prepare_upload', { p_code_id: id, p_ext: ext });
      const uploaded = await fetch(`${base}/storage/v1/object/openings/${path}`, { method: 'POST', headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': AUDIO[ext], 'x-upsert': 'false' }, body: bytes, cache: 'no-store' });
      if (!uploaded.ok) { const detail = await uploaded.text(); console.error('Supabase Storage upload failed:', uploaded.status, detail); return fail('Le stockage a refusé le fichier. Vérifie le format puis réessaie.', 502); }
      await rpc('app_save_entry', { p_code_id: id, p_position: position, p_title: title, p_path: path, p_duration: Math.round(duration) });
      return Response.json({ ok: true });
    }
    const body = await req.json();
    if (body.action === 'swap') {
      await rpc('app_swap_entries', { p_code_id: id, p_a: body.a, p_b: body.b });
      return Response.json({ ok: true });
    }
    if (body.action === 'delete') {
      await rpc('app_delete_entry', { p_code_id: id, p_position: body.position });
      return Response.json({ ok: true });
    }
    return fail('Action inconnue.');
  } catch (e) { console.error('Opening upload failed:', e); return fail('Échec du transfert ou de l’enregistrement. Réessaie.', 502); }
}
