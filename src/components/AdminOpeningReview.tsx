'use client';
import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import AdminUploadForParticipant from './AdminUploadForParticipant';
import './admin.css';
type Entry = { id:string; pseudo:string; position:number; title:string; audio_key:string; duration_sec:number; size_bytes:number; created_at:string; };
type Participant = {id:string;pseudo:string;entries:{position:number;title:string}[]};
type Data = { tournament:string|null; entries:Entry[]; publicBase:string; participants:Participant[]; uploadTournament:{name:string}|null; };
type Hashed = { id:string; hash:string; };
const size = (n:number) => (n/1e6).toFixed(2).replace('.',',')+' Mo';
export default function AdminOpeningReview() {
  const [data,setData]=useState<Data|null>(null);
  const [filter,setFilter]=useState('all');
  const [search,setSearch]=useState('');
  const [hashes,setHashes]=useState<Record<string,string>>({});
  const [checking,setChecking]=useState(false);
  const [progress,setProgress]=useState('');
  const [error,setError]=useState('');
  const load=useCallback(async()=>{
    setError('');
    try { const r=await fetch('/api/admin/openings',{cache:'no-store'}); const d=await r.json(); if(!r.ok) throw new Error(d.error||'Chargement impossible.'); setData(d); setHashes({}); }
    catch(e){setError(e instanceof Error?e.message:'Connexion impossible.');}
  },[]);
  useEffect(()=>{load();},[load]);
  const entries=data?.entries||[];
  const shown=useMemo(()=>entries.filter(e=>(filter==='all'||String(e.position)===filter)&&(!search||e.pseudo.toLowerCase().includes(search.toLowerCase())||e.title.toLowerCase().includes(search.toLowerCase()))),[entries,filter,search]);
  const groups=useMemo(()=>{
    const m=new Map<string,Entry[]>();
    for(const e of entries){const h=hashes[e.id];if(h){const a=m.get(h)||[];a.push(e);m.set(h,a);}}
    return [...m.entries()].filter(([,a])=>a.length>1);
  },[entries,hashes]);
  async function detect(){
    if(!data||checking)return;
    setChecking(true);setError('');setProgress('Préparation…');
    const next:Record<string,string>={};
    try{
      for(let i=0;i<entries.length;i++){
        const e=entries[i];
        setProgress(`Analyse ${i+1}/${entries.length} — ${e.pseudo}`);
        const response=await fetch(`${data.publicBase}/${e.audio_key.split('/').map(encodeURIComponent).join('/')}`);
        if(!response.ok)throw new Error(`Audio inaccessible pour ${e.pseudo} (opening ${e.position}).`);
        const bytes=await response.arrayBuffer();
        const digest=await crypto.subtle.digest('SHA-256',bytes);
        next[e.id]=Array.from(new Uint8Array(digest)).map(b=>b.toString(16).padStart(2,'0')).join('');
        setHashes({...next});
      }
      setProgress('Analyse terminée.');
    }catch(e){setError(e instanceof Error?e.message:'Analyse impossible.');}
    finally{setChecking(false);}
  }
  return <section className="adm">
    <div style={{display:'flex',justifyContent:'space-between',alignItems:'center',gap:12,flexWrap:'wrap'}}>
      <div><h2>Contrôle des openings</h2><p className="muted" style={{margin:'4px 0 0'}}>Écoute et compare les fichiers envoyés par les participants.</p></div>
      <Link href="/admin" className="ghost" style={{textDecoration:'none'}}>← Administration</Link>
    </div>
    <AdminUploadForParticipant onSaved={load} participants={data?.participants||[]} tournament={data?.uploadTournament?.name||''}/>
    {data?.tournament&&<p className="muted">Tournoi : <b>{data.tournament}</b></p>}
    {!data?.tournament&&data&&<p className="muted">Aucun tournoi actif ou récent.</p>}
    <div style={{display:'grid',gridTemplateColumns:'repeat(3,minmax(0,1fr))',gap:8,margin:'14px 0'}}>
      <div className="stat"><b style={{fontSize:22}}>{entries.length}</b><div className="muted">Fichiers envoyés</div></div>
      <div className="stat"><b style={{fontSize:22}}>{groups.length}</b><div className="muted">Groupes de fichiers identiques</div></div>
      <div className="stat"><b style={{fontSize:22}}>{Object.keys(hashes).length}/{entries.length}</b><div className="muted">Fichiers analysés</div></div>
    </div>
    <button type="button" onClick={detect} disabled={checking||entries.length===0}>{checking?'Analyse en cours…':'Vérifier les fichiers identiques'}</button>
    {progress&&<p className="muted" role="status">{progress}</p>}
    {groups.length>0&&<div className="fresh" style={{borderColor:'var(--a)'}}><b>Fichiers strictement identiques détectés</b><p className="muted">Ces fichiers ont exactement le même contenu numérique. Vérifie les participants concernés.</p>{groups.map(([hash,items])=><div key={hash} style={{padding:'10px 0',borderTop:'1px solid var(--line)'}}><b>{items.length} participants — même fichier</b><ul>{items.map(e=><li key={e.id}>{e.pseudo} · Opening {e.position} · {e.title}</li>)}</ul></div>)}</div>}
    {hashes&&Object.keys(hashes).length>0&&groups.length===0&&Object.keys(hashes).length===entries.length&&<p className="msg">Aucun fichier strictement identique détecté.</p>}
    {error&&<p className="err" role="alert">{error}</p>}
    <div className="seg small" role="group" aria-label="Filtrer par numéro d'opening, y compris les demi-finales et la finale">
      {[['all','Tous'],['1','Opening 1'],['2','Opening 2'],['3','Opening 3'],['4','Opening 4'],['5','Opening 5']].map(([v,l])=><button key={v} type="button" className={filter===v?'on':''} aria-pressed={filter===v} onClick={()=>setFilter(v)}>{l}</button>)}
    </div>
    <input value={search} onChange={e=>setSearch(e.target.value)} placeholder="Rechercher un participant ou un titre…" style={{width:'100%',marginBottom:12,letterSpacing:0}}/>
    <div style={{display:'grid',gap:10}}>
      {shown.map(e=><article key={e.id} className="stat" style={{margin:0}}>
        <div style={{display:'flex',justifyContent:'space-between',gap:10,alignItems:'center'}}><b>{e.pseudo}</b><span className="chip">{'Opening '+e.position}</span></div>
        <p style={{margin:'5px 0'}}>{e.title}</p>
        <audio controls preload="none" src={`${data?.publicBase}/${e.audio_key.split('/').map(encodeURIComponent).join('/')}`} style={{width:'100%'}}/>
        <p className="muted small">{Math.floor(e.duration_sec/60)}:{String(e.duration_sec%60).padStart(2,'0')} · {size(e.size_bytes)} · Envoyé le {new Date(e.created_at).toLocaleString('fr-FR')}</p>
        {hashes[e.id]&&<p className="muted small">Empreinte SHA-256 : {hashes[e.id].slice(0,16)}…</p>}
      </article>)}
      {shown.length===0&&<p className="muted">Aucun opening trouvé.</p>}
    </div>
    <button type="button" className="ghost" onClick={load}>Actualiser les openings</button>
  </section>;
}
