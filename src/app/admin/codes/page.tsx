import { redirect } from 'next/navigation';
import { getSession } from '@/lib/session';
import AdminCodes from '@/components/AdminCodes';
export const dynamic='force-dynamic';
export default async function AdminSection(){const s=await getSession();if(!s)redirect('/login');if(s.role!=='admin')redirect('/');return <section className="page"><AdminCodes/></section>;}
