import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export async function GET() {
 const s=await getSession();
 const data=await rpc<any>(s ? 'app_bracket' : 'app_public_bracket', s ? {p_code_id:s.id} : {});
 const profiles=await rpc<{pseudo:string;avatar_url:string|null}[]>('app_public_profile_avatars').catch(()=>[]);
 const avatars=new Map((profiles||[]).map(p=>[String(p.pseudo||'').trim().toLowerCase(),p.avatar_url]));
 const enrich=(value:any):any=>{
  if(Array.isArray(value))return value.map(enrich);
  if(value&&typeof value==='object'){
   const out:any={};for(const [k,v] of Object.entries(value))out[k]=enrich(v);
   if(typeof out.pseudo==='string')out.avatar_url=avatars.get(out.pseudo.trim().toLowerCase())||null;
   return out;
  }
  return value;
 };
 return Response.json(enrich(data));
}
