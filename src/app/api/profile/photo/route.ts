import { getSession } from '@/lib/session';
import { rpc } from '@/lib/db';

const url = process.env.SUPABASE_URL!;
const key = process.env.SUPABASE_KEY!;
const allowedRoles = ['participant', 'admin', 'jury'];

export async function POST(req: Request) {
  try {
    const s = await getSession();
    if (!s) return Response.json({ error: 'Session expirée. Reconnecte-toi.' }, { status: 401 });
    if (!allowedRoles.includes(s.role)) return Response.json({ error: 'Cette fonction est réservée aux participants, administrateurs et membres du jury.' }, { status: 403 });

    const form = await req.formData();
    const file = form.get('photo');
    if (!(file instanceof File)) return Response.json({ error: 'Choisis une image.' }, { status: 400 });
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) return Response.json({ error: 'Formats acceptés : JPG, PNG ou WEBP.' }, { status: 400 });
    if (file.size === 0 || file.size > 1024 * 1024) return Response.json({ error: 'La photo doit peser au maximum 1 Mo.' }, { status: 400 });

    const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/png' ? 'png' : 'webp';
    const path = `${s.id}/avatar.${ext}`;
    const bytes = await file.arrayBuffer();
    const up = await fetch(`${url}/storage/v1/object/avatars/${path}`, {
      method: 'POST',
      headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': file.type, 'x-upsert': 'true', 'Cache-Control': '3600' },
      body: bytes
    });
    if (!up.ok) {
      const detail = await up.text();
      console.error('Avatar upload failed', up.status, detail);
      return Response.json({ error: 'Envoi de la photo impossible. Réessaie dans un instant.' }, { status: 502 });
    }

    const avatarUrl = `${url}/storage/v1/object/public/avatars/${path}?v=${Date.now()}`;
    const saved = await rpc<boolean>('app_set_avatar_url', { p_id: s.id, p_avatar_url: avatarUrl });
    if (!saved) {
      console.error('Avatar profile update rejected', { role: s.role });
      return Response.json({ error: 'Photo envoyée, mais impossible de mettre à jour le profil.' }, { status: 502 });
    }
    return Response.json({ ok: true, avatar_url: avatarUrl });
  } catch (e) {
    console.error('Profile photo POST failed', e);
    return Response.json({ error: 'Erreur serveur pendant l’envoi de la photo.' }, { status: 500 });
  }
}

export async function DELETE() {
  try {
    const s = await getSession();
    if (!s) return Response.json({ error: 'Session expirée.' }, { status: 401 });
    if (!allowedRoles.includes(s.role)) return Response.json({ error: 'Cette fonction est réservée aux participants, administrateurs et membres du jury.' }, { status: 403 });

    const current = await rpc<string | null>('app_get_avatar_url', { p_id: s.id });
    const cleared = await rpc<boolean>('app_set_avatar_url', { p_id: s.id, p_avatar_url: null });
    if (!cleared) return Response.json({ error: 'Impossible de retirer la photo.' }, { status: 502 });

    if (current) {
      const marker = '/object/public/avatars/';
      const at = current.indexOf(marker);
      if (at >= 0) {
        const objectPath = current.slice(at + marker.length).split('?')[0];
        const removed = await fetch(`${url}/storage/v1/object/avatars/${objectPath}`, {
          method: 'DELETE',
          headers: { apikey: key, Authorization: `Bearer ${key}` }
        });
        if (!removed.ok) console.error('Avatar object deletion failed', removed.status, await removed.text());
      }
    }
    return Response.json({ ok: true });
  } catch (e) {
    console.error('Profile photo DELETE failed', e);
    return Response.json({ error: 'Erreur serveur.' }, { status: 500 });
  }
}
