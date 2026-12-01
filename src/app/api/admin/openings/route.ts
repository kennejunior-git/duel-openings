import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export const dynamic = 'force-dynamic';
const base = process.env.SUPABASE_URL!;
const fail = (message:string, status=400) => Response.json({error:message},{status});
const exts = new Set(['mp3','aac','ogg','m4a']);
async function admin(){const s=await getSession();return s?.role==='admin'?s:null;}
export async function GET(){
  const s=await admin();
  if(!s)return fail('Accès réservé à l’administration.',403);
  try{
    const [library,participants]=await Promise.all([
      rpc<any>('app_admin_opening_library',{p_admin_id:s.id}),
      rpc<any>('app_admin_participant_list',{p_admin_id:s.id})
    ]);
    return Response.json({...library,participants:participants.participants||[],uploadTournament:participants.tournament,publicBase:`${base}/storage/v1/object/public/openings`});
  }catch(e){console.error('Bibliothèque des openings:',e);return fail('Impossible de charger les openings et les participants.',500);}
}
export async function POST(req:Request){
  const s=await admin();
  if(!s)return fail('Accès réservé à l’administration.',403);
  try{
    const b=await req.json();
    const participantId=String(b.participantId||'');
    if(!/^[0-9a-f-]{36}$/i.test(participantId))return fail('Participant invalide.');
    if(b.action==='prepare'){
      const ext=String(b.ext||'').toLowerCase();
      if(!exts.has(ext))return fail('Format refusé. Seuls MP3, AAC, OGG et M4A sont acceptés.');
      const path=await rpc<string>('app_admin_prepare_upload',{p_admin_id:s.id,p_participant_id:participantId,p_ext:ext});
      return Response.json({path,uploadUrl:`${base}/storage/v1/object/openings/${path}`,key:process.env.SUPABASE_ANON_JWT});
    }
    if(b.action==='save'){
      await rpc('app_admin_save_entry',{p_admin_id:s.id,p_participant_id:participantId,p_position:Number(b.position),p_title:String(b.title||''),p_path:String(b.path||''),p_duration:Math.round(Number(b.duration))});
      return Response.json({ok:true});
    }
    return fail('Action inconnue.');
  }catch(e){console.error('Envoi admin pour participant:',e);return fail("Impossible d’enregistrer cet opening. Vérifie que le tournoi accepte encore les envois et que le fichier est valide.");}
}
