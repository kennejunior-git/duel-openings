import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export async function GET() {
 const s=await getSession();if(!s)return Response.json({}, {status:401});
 const rows=await rpc<any[]>('app_leaderboard',{p_code_id:s.id});
 const profiles=await rpc<{pseudo:string;avatar_url:string|null}[]>('app_public_profile_avatars').catch(()=>[]);
 const avatars=new Map((profiles||[]).map(p=>[String(p.pseudo||'').trim().toLowerCase(),p.avatar_url]));
 return Response.json((Array.isArray(rows)?rows:[]).map(p=>({...p,avatar_url:avatars.get(String(p.pseudo||'').trim().toLowerCase())||null})));
}
