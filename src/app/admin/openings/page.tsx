import { redirect } from 'next/navigation';
import { getSession } from '@/lib/session';
import AdminOpeningReview from '@/components/AdminOpeningReview';
export const dynamic='force-dynamic';
export default async function AdminOpeningsPage(){const s=await getSession();if(!s)redirect('/login');if(s.role!=='admin')redirect('/');return <section className="page"><AdminOpeningReview/></section>;}
