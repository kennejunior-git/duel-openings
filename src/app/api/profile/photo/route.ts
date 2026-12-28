import { getSession } from '@/lib/session';
const url=process.env.SUPABASE_URL!;
const key=process.env.SUPABASE_KEY!;
export async function POST(req:Request){
 try{
  const s=await getSession();
  if(!s)return Response.json({error:'Session expirée. Reconnecte-toi.'},{status:401});
  if(s.role!=='participant')return Response.json({error:'Réservé aux participants.'},{status:403});
  const form=await req.formData();
  const file=form.get('photo');
  if(!(file instanceof File))return Response.json({error:'Choisis une image.'},{status:400});
  if(!['image/jpeg','image/png','image/webp'].includes(file.type))return Response.json({error:'Formats acceptés : JPG, PNG ou WEBP.'},{status:400});
  if(file.size===0||file.size>1024*1024)return Response.json({error:'La photo doit peser au maximum 1 Mo.'},{status:400});
  const ext=file.type==='image/jpeg'?'jpg':file.type==='image/png'?'png':'webp';
  const path=`${s.id}/avatar.${ext}`;
  const bytes=await file.arrayBuffer();
  const up=await fetch(`${url}/storage/v1/object/avatars/${path}`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':file.type,'x-upsert':'true','Cache-Control':'3600'},body:bytes});
  if(!up.ok){const detail=await up.text();console.error('Avatar upload failed',up.status,detail);return Response.json({error:'Envoi de la photo impossible. Réessaie dans un instant.'},{status:502});}
  const avatarUrl=`${url}/storage/v1/object/public/avatars/${path}?v=${Date.now()}`;
  const update=await fetch(`${url}/rest/v1/codes?id=eq.${s.id}`,{method:'PATCH',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json',Prefer:'return=minimal'},body:JSON.stringify({avatar_url:avatarUrl})});
  if(!update.ok){console.error('Avatar profile update failed',update.status,await update.text());return Response.json({error:'Photo envoyée, mais impossible de mettre à jour le profil.'},{status:502});}
  return Response.json({ok:true,avatar_url:avatarUrl});
 }catch(e){console.error(e);return Response.json({error:'Erreur serveur pendant l’envoi de la photo.'},{status:500});}
}
export async function DELETE(){
 try{
  const s=await getSession();
  if(!s)return Response.json({error:'Session expirée.'},{status:401});
  if(s.role!=='participant')return Response.json({error:'Réservé aux participants.'},{status:403});
  const read=await fetch(`${url}/rest/v1/codes?id=eq.${s.id}&select=avatar_url`,{headers:{apikey:key,Authorization:`Bearer ${key}`},cache:'no-store'});
  if(!read.ok)return Response.json({error:'Profil indisponible.'},{status:502});
  const rows=await read.json();const current=rows?.[0]?.avatar_url as string|undefined;
  const del=await fetch(`${url}/rest/v1/codes?id=eq.${s.id}`,{method:'PATCH',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json',Prefer:'return=minimal'},body:JSON.stringify({avatar_url:null})});
  if(!del.ok)return Response.json({error:'Impossible de retirer la photo.'},{status:502});
  if(current){const marker='/object/public/avatars/';const at=current.indexOf(marker);if(at>=0){const objectPath=current.slice(at+marker.length).split('?')[0];await fetch(`${url}/storage/v1/object/avatars/${objectPath}`,{method:'DELETE',headers:{apikey:key,Authorization:`Bearer ${key}`}});}}
  return Response.json({ok:true});
 }catch(e){console.error(e);return Response.json({error:'Erreur serveur.'},{status:500});}
}
