import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export const dynamic = 'force-dynamic';
const base = process.env.SUPABASE_URL!;
const key = process.env.SUPABASE_ANON_JWT!;
const fail = (message:string,status=400) => Response.json({error:message},{status});
const AUDIO:Record<string,string>={mp3:'audio/mpeg',aac:'audio/aac',ogg:'audio/ogg',m4a:'audio/mp4'};
async function admin(){const s=await getSession();return s?.role==='admin'?s:null;}
export async function GET(){
 const s=await admin();if(!s)return fail('Accès réservé à l’administration.',403);
 try{
  const [library,participants]=await Promise.all([rpc<any>('app_admin_opening_library',{p_admin_id:s.id}),rpc<any>('app_admin_participant_list',{p_admin_id:s.id})]);
  return Response.json({...library,participants:participants.participants||[],uploadTournament:participants.tournament,publicBase:`${base}/storage/v1/object/public/openings`});
 }catch(e){console.error('Bibliothèque des openings:',e);return fail('Impossible de charger les openings et les participants.',500);}
}
export async function POST(req:Request){
 const s=await admin();if(!s)return fail('Accès réservé à l’administration.',403);
 try{
  const form=await req.formData();
  if(form.get('action')!=='upload')return fail('Action inconnue.');
  const participantId=String(form.get('participantId')||''),file=form.get('file');
  if(!/^[0-9a-f-]{36}$/i.test(participantId))return fail('Participant invalide.');
  if(!(file instanceof File))return fail('Fichier audio manquant.');
  if(file.size<1||file.size>3_500_000)return fail('Fichier trop volumineux. Maximum 3,5 Mo.');
  const ext=file.name.toLowerCase().split('.').pop()||'';
  if(!Object.prototype.hasOwnProperty.call(AUDIO,ext))return fail('Format refusé. Seuls MP3, AAC, OGG et M4A sont acceptés.');
  if(file.type&&file.type.toLowerCase()!==AUDIO[ext]&&!(ext==='m4a'&&file.type.toLowerCase()==='audio/x-m4a')&&!(ext==='aac'&&file.type.toLowerCase()==='audio/x-aac')&&!(ext==='mp3'&&file.type.toLowerCase()==='audio/mp3'))return fail('Le type du fichier ne correspond pas à son extension.');
  const position=Number(form.get('position')),title=String(form.get('title')||'').trim(),duration=Number(form.get('duration'));
  if(!Number.isInteger(position)||position<1||position>3||title.length<2||title.length>80||!Number.isFinite(duration)||duration<1||duration>150)return fail('Titre, numéro ou durée invalide. Maximum 2 min 30.');
  const path=await rpc<string>('app_admin_prepare_upload',{p_admin_id:s.id,p_participant_id:participantId,p_ext:ext});
  const uploaded=await fetch(`${base}/storage/v1/object/openings/${path}`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':AUDIO[ext],'x-upsert':'false'},body:await file.arrayBuffer(),cache:'no-store'});
  if(!uploaded.ok){const detail=await uploaded.text();console.error('Admin Storage upload failed:',uploaded.status,detail);return fail('Le stockage a refusé le fichier. Vérifie le format puis réessaie.',502);}
  await rpc('app_admin_save_entry',{p_admin_id:s.id,p_participant_id:participantId,p_position:position,p_title:title,p_path:path,p_duration:Math.round(duration)});
  return Response.json({ok:true});
 }catch(e){console.error('Envoi admin pour participant:',e);return fail('Échec du transfert ou de l’enregistrement. Réessaie avec une connexion stable.',502);}
}
