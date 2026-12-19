'use client';
import { useCallback, useEffect, useMemo, useState } from 'react';
import './admin.css';
type Participant = { pseudo: string; openings_count: number; opening_1: boolean; opening_2: boolean; opening_3: boolean };
type JuryMember = { pseudo: string; has_voted: boolean; vote_count?: number; votes_required?: number };
type Data = { tournament: string | null; participants: Participant[]; jury_total: number; jury_voted: number; jury_votes: number; jury_required: number; jury_round: number | null; jury_members: JuryMember[] };
export default function AdminOpeningProgress() {
  const [data, setData] = useState<Data | null>(null);
  const [filter, setFilter] = useState('all');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    setBusy(true); setError('');
    try {
      const r = await fetch('/api/admin/opening-progress', { cache: 'no-store' });
      const d = await r.json();
      if (!r.ok) throw new Error(d.error || 'Chargement impossible.');
      setData(d);
    } catch (e) { setError(e instanceof Error ? e.message : 'Connexion impossible.'); }
    finally { setBusy(false); }
  }, []);
  useEffect(() => { load(); }, [load]);
  useEffect(() => {
    if (!data?.tournament) return;
    const refresh = () => { if (document.visibilityState === 'visible') void load(); };
    const timer = window.setInterval(refresh, 15000);
    document.addEventListener('visibilitychange', refresh);
    return () => { window.clearInterval(timer); document.removeEventListener('visibilitychange', refresh); };
  }, [data?.tournament, load]);
  const shown = useMemo(() => (data?.participants || []).filter(p => filter === 'all' || (filter === 'none' ? p.openings_count === 0 : filter === 'one' ? p.openings_count === 1 : filter === 'two' ? p.openings_count === 2 : p.openings_count === 3)), [data, filter]);
  const totals = useMemo(() => [0,1,2,3].map(n => (data?.participants || []).filter(p => p.openings_count === n).length), [data]);
  const juryPending = (data?.jury_members || []).filter(j => (j.vote_count ?? 0) < (j.votes_required ?? 0));
  return <section className="adm">
    <h2>Suivi des openings par participant</h2>
    {data?.tournament && <p className="muted">Tournoi : <b>{data.tournament}</b></p>}
    {!data?.tournament && data && <p className="muted">Aucun tournoi en préparation ou en cours.</p>}
    {data && <div style={{display:'grid',gridTemplateColumns:'repeat(auto-fit,minmax(105px,1fr))',gap:8,marginBottom:14}}>
      <div style={{border:'1px solid var(--line,#333)',borderRadius:10,padding:10}}><div className="muted" style={{fontSize:12}}>🗳️ Votes du jury {data.jury_round ? `— Tour ${data.jury_round}` : ""}</div><b style={{fontSize:24}}>{data.jury_votes}/{data.jury_required}</b><div className="muted" style={{fontSize:11}}>Votes enregistrés sur le total attendu</div></div>
      <div style={{border:'1px solid var(--line,#333)',borderRadius:10,padding:10}}><div className="muted" style={{fontSize:12}}>✅ Jurés ayant terminé</div><b style={{fontSize:24}}>{data.jury_voted}/{data.jury_total}</b><div className="muted" style={{fontSize:11}}>Ont voté dans chaque combat</div></div>
      {['Aucun','1 opening','2 openings','3 openings'].map((label,n)=><div key={label} style={{border:'1px solid var(--line,#333)',borderRadius:10,padding:10}}><div className="muted" style={{fontSize:12}}>{label}</div><b style={{fontSize:24}}>{totals[n]}</b></div>)}
    </div>}
    {data && <div style={{border:'1px solid var(--line,#333)',borderRadius:12,padding:12,marginBottom:16}}>
      <h3 style={{margin:'0 0 10px'}}>🗳️ Suivi détaillé du jury {data.jury_round ? `— Tour ${data.jury_round}` : ""}</h3>
      <p className="muted" style={{margin:'0 0 10px',fontSize:13}}>Le compteur se met à jour automatiquement toutes les 15 secondes lorsque cette page est visible.</p>
      {juryPending.length === 0
        ? <p style={{margin:0}}>✅ Tous les membres du jury ont voté dans chaque combat.</p>
        : <ul style={{margin:0,paddingLeft:20}}>{juryPending.map((j, i) => <li key={`${j.pseudo ?? 'jury'}-${i}`} style={{padding:'4px 0',fontWeight:600}}>{j.pseudo} <span style={{color:'#f59e0b',fontWeight:400,fontSize:12}}>— {j.vote_count ?? 0}/{j.votes_required ?? 0} votes</span></li>)}</ul>}
      <details style={{marginTop:10}}>
        <summary style={{cursor:'pointer'}}>Voir tous les membres du jury ({data.jury_total})</summary>
        <ul style={{margin:'8px 0 0',paddingLeft:20}}>{data.jury_members.map((j, i) => <li key={`${j.pseudo ?? 'jury'}-${i}`} style={{padding:'3px 0'}}>{j.pseudo} — {j.vote_count ?? 0}/{j.votes_required ?? 0} votes {j.has_voted ? '✅' : '⏳'}</li>)}</ul>
      </details>
    </div>}
    <div className="seg small" role="group" aria-label="Filtrer les participants">
      {[['all','Tous'],['none','0'],['one','1'],['two','2'],['three','3']].map(([v,label])=><button type="button" key={v} className={filter===v?'on':''} aria-pressed={filter===v} onClick={()=>setFilter(v)}>{label}</button>)}
    </div>
    {error && <p className="msg" role="alert">{error}</p>}
    {data && <div style={{overflowX:'auto'}}>
      <table style={{width:'100%',borderCollapse:'collapse',fontSize:14}}>
        <thead><tr><th style={{textAlign:'left',padding:'9px 6px'}}>Participant</th><th style={{padding:6}}>Nombre</th><th style={{padding:6}}>OP 1</th><th style={{padding:6}}>OP 2</th><th style={{padding:6}}>OP 3</th></tr></thead>
        <tbody>{shown.map((p,i)=><tr key={`${p.pseudo ?? 'participant'}-${i}`} style={{borderTop:'1px solid var(--line,#333)'}}>
          <td style={{padding:'10px 6px',fontWeight:600}}>{p.pseudo}</td>
          <td style={{padding:6,textAlign:'center',fontWeight:700}}>{p.openings_count}/3</td>
          {[p.opening_1,p.opening_2,p.opening_3].map((ok,i)=><td key={i} style={{padding:6,textAlign:'center'}}><span aria-label={ok?'Envoyé':'Manquant'}>{ok?'✅':'—'}</span></td>)}
        </tr>)}</tbody>
      </table>
      {shown.length===0 && <p className="muted">Aucun participant dans cette catégorie.</p>}
    </div>}
    <button type="button" className="ghost" onClick={load} disabled={busy}>{busy?'Actualisation…':'Actualiser la liste'}</button>
  </section>;
}
