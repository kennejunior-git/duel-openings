import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export async function GET() {
 const s=await getSession();if(!s)return Response.json({}, {status:401});
 const data=await rpc<any>('app_bracket',{p_code_id:s.id});
 const response=await fetch(`${process.env.SUPABASE_URL}/rest/v1/codes?select=pseudo,avatar_url&active=eq.true&role=eq.participant`,{headers:{apikey:process.env.SUPABASE_KEY!,Authorization:`Bearer ${process.env.SUPABASE_KEY}`},cache:'no-store'});
 const profiles:any[]=response.ok?await response.json():[];
 const avatars=new Map(profiles.map(p=>[String(p.pseudo||'').trim().toLowerCase(),p.avatar_url]));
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
