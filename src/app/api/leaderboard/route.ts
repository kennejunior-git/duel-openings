import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export async function GET() {
 const s=await getSession();if(!s)return Response.json({}, {status:401});
 const rows=await rpc<any[]>('app_leaderboard',{p_code_id:s.id});
 const response=await fetch(`${process.env.SUPABASE_URL}/rest/v1/codes?select=pseudo,avatar_url&active=eq.true&role=eq.participant`,{headers:{apikey:process.env.SUPABASE_KEY!,Authorization:`Bearer ${process.env.SUPABASE_KEY}`},cache:'no-store'});
 const profiles: any[]=response.ok?await response.json():[];
 const avatars=new Map(profiles.map(p=>[String(p.pseudo||'').trim().toLowerCase(),p.avatar_url]));
 return Response.json((Array.isArray(rows)?rows:[]).map(p=>({...p,avatar_url:avatars.get(String(p.pseudo||'').trim().toLowerCase())||null})));
}
