import { rpc } from '@/lib/db';
import { getSession } from '@/lib/session';
export async function GET() {
 const s=await getSession();if(!s)return Response.json({}, {status:401});
 const rows=await rpc<any[]>('app_leaderboard',{p_code_id:s.id});
 const profiles=await rpc<any[]>('app_public_participant_avatars');
 const avatars=new Map((Array.isArray(profiles)?profiles:[]).map(p=>[String(p.pseudo||'').trim().toLowerCase(),p.avatar_url]));
 return Response.json((Array.isArray(rows)?rows:[]).map(p=>({...p,avatar_url:avatars.get(String(p.pseudo||'').trim().toLowerCase())||null})));
}
