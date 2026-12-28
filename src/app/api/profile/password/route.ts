import { getSession, setSession } from '@/lib/session';
import { rpc } from '@/lib/db';
export async function POST(req: Request) {
  try {
    const session = await getSession();
    if (!session) return Response.json({ error:'Session expirée. Reconnecte-toi.' }, { status:401 });
    if (session.role !== 'participant') return Response.json({ error:'Cette option est réservée aux participants.' }, { status:403 });
    const body = await req.json();
    const currentSecret = String(body.currentSecret || '');
    const newPassword = String(body.newPassword || '');
    if (!currentSecret || newPassword.length < 8 || newPassword.length > 128) {
      return Response.json({ error:'Vérifie les champs. Le nouveau mot de passe doit contenir au moins 8 caractères.' }, { status:400 });
    }
    const result = await rpc<{ok:boolean;error?:string;session_version?:number}>('app_change_password', {
      p_id:session.id,
      p_session_version:session.session_version,
      p_current_secret:currentSecret,
      p_new_password:newPassword
    });
    if (!result?.ok || typeof result.session_version !== 'number') {
      return Response.json({ error:result?.error || 'Impossible de modifier le mot de passe.' }, { status:400 });
    }
    await setSession({...session,session_version:result.session_version});
    return Response.json({ok:true});
  } catch (error) {
    console.error(error);
    return Response.json({error:'Erreur du serveur. Réessaie.'},{status:500});
  }
}
