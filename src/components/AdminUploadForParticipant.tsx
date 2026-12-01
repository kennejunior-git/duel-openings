'use client';
import { useEffect, useState } from 'react';

type Participant = { id:string; pseudo:string; entries:{position:number;title:string}[] };
type Props = { onSaved:()=>void };
const MIME:Record<string,string>={mp3:'audio/mpeg',aac:'audio/aac',ogg:'audio/ogg'};
const EXT:Record<string,string>={'audio/mpeg':'mp3','audio/mp3':'mp3','audio/aac':'aac','audio/x-aac':'aac','audio/ogg':'ogg'};
const MAX=3_500_000;
function getDuration(file:File):Promise<number>{
  return new Promise((resolve,reject)=>{
    const audio=new Audio(),url=URL.createObjectURL(file);
    audio.preload='metadata';
    audio.onloadedmetadata=()=>{URL.revokeObjectURL(url);Number.isFinite(audio.duration)?resolve(audio.duration):reject(new Error('Durée audio illisible.'));};
    audio.onerror=()=>{URL.revokeObjectURL(url);reject(new Error('Impossible de lire ce fichier audio.'));};
    audio.src=url;
  });
}
export default function AdminUploadForParticipant({onSaved}:Props){
  const [participants,setParticipants]=useState<Participant[]>([]);
  const [tournament,setTournament]=useState('');
  const [participant,setParticipant]=useState('');
  const [position,setPosition]=useState('1');
  const [title,setTitle]=useState('');
  const [file,setFile]=useState<File|null>(null);
  const [replace,setReplace]=useState(false);
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState('');
  const [success,setSuccess]=useState('');
  useEffect(()=>{
    let active=true;
    fetch('/api/admin/openings',{cache:'no-store'}).then(async r=>{const d=await r.json();if(!r.ok)throw new Error(d.error||'Chargement impossible.');if(active){setParticipants(d.participants||[]);setTournament(d.uploadTournament?.name||'');}}).catch(e=>{if(active)setError(e.message||'Impossible de charger les participants.');});
    return()=>{active=false;};
  },[]);
  const selected=participants.find(p=>p.id===participant);
  const existing=selected?.entries.find(e=>e.position===Number(position));
  function choose(f?:File){setError('');setSuccess('');if(!f){setFile(null);return;}const ext=f.name.toLowerCase().split('.').pop()||'',mime=f.type.toLowerCase();if(!Object.prototype.hasOwnProperty.call(MIME,ext)||mime.startsWith('image/')||mime.startsWith('video/')||(mime&&EXT[mime]!==ext)){setFile(null);setError('Format refusé : seuls MP3, AAC et OGG sont acceptés.');return;}if(f.size>MAX){setFile(null);setError('Fichier trop volumineux : maximum 3,5 Mo.');return;}setFile(f);}
  async function submit(){
    setError('');setSuccess('');
    if(!participant)return setError('Choisis un participant.');
    if(title.trim().length<2||title.trim().length>80)return setError('Le titre doit contenir entre 2 et 80 caractères.');
    if(!file)return setError('Choisis un fichier audio.');
    if(existing&&!replace)return setError('Cet opening existe déjà. Coche la confirmation pour le remplacer.');
    setBusy(true);
    try{
      const d=await getDuration(file);if(d>150)throw new Error('Durée maximale : 2 min 30.');
      const ext=file.name.toLowerCase().split('.').pop()!;
      const prepRes=await fetch('/api/admin/openings',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({action:'prepare',participantId:participant,ext})});
      const prep=await prepRes.json();if(!prepRes.ok)throw new Error(prep.error||'Préparation impossible.');
      const up=await fetch(prep.uploadUrl,{method:'POST',headers:{apikey:prep.key,Authorization:`Bearer ${prep.key}`,'Content-Type':MIME[ext]},body:file});
      if(!up.ok)throw new Error('Le stockage a refusé le fichier audio.');
      const saveRes=await fetch('/api/admin/openings',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({action:'save',participantId:participant,position:Number(position),title:title.trim(),path:prep.path,duration:Math.round(d)})});
      const saved=await saveRes.json();if(!saveRes.ok)throw new Error(saved.error||'Enregistrement impossible.');
      setSuccess(`Opening ${position} enregistré pour ${selected?.pseudo||'le participant'}.`);
      setFile(null);setTitle('');setReplace(false);
      const r=await fetch('/api/admin/openings',{cache:'no-store'});const fresh=await r.json();if(r.ok)setParticipants(fresh.participants||[]);
      onSaved();
    }catch(e){setError(e instanceof Error?e.message:'Une erreur est survenue.');}
    finally{setBusy(false);}
  }
  return <div className="stat" style={{margin:'1rem 0',display:'grid',gap:10}}>
    <div><b>Envoyer un opening à la place d’un participant</b><p className="muted small" style={{margin:'4px 0 0'}}>L’administrateur peut enregistrer le fichier audio fourni par le participant. L’envoi est possible uniquement tant que le tournoi accepte les openings.</p></div>
    {tournament&&<p className="muted small" style={{margin:0}}>Tournoi : {tournament}</p>}
    <label>Participant
      <select value={participant} onChange={e=>{setParticipant(e.target.value);setReplace(false);setSuccess('');}} style={{width:'100%',padding:12,background:'var(--night)',color:'var(--paper)',border:'1px solid var(--line)',borderRadius:8}}>
        <option value="">Sélectionner un participant</option>
        {participants.map(p=><option key={p.id} value={p.id}>{p.pseudo} · {p.entries.length}/3 openings</option>)}
      </select>
    </label>
    <label>Numéro de l’opening
      <select value={position} onChange={e=>{setPosition(e.target.value);setReplace(false);}} style={{width:'100%',padding:12,background:'var(--night)',color:'var(--paper)',border:'1px solid var(--line)',borderRadius:8}}>
        {[1,2,3].map(n=><option key={n} value={n}>Opening {n}</option>)}
      </select>
    </label>
    {existing&&<p className="muted small" style={{margin:0}}>Déjà enregistré : <b>{existing.title}</b>. Le remplacement est possible avec confirmation.</p>}
    <label>Titre de l’opening
      <input value={title} maxLength={80} onChange={e=>setTitle(e.target.value)} placeholder="Anime – nom de l’opening" style={{width:'100%',boxSizing:'border-box'}}/>
    </label>
    <label>Fichier audio
      <input type="file" accept=".mp3,.aac,.ogg,audio/mpeg,audio/aac,audio/ogg" onChange={e=>choose(e.target.files?.[0])} style={{width:'100%'}}/>
    </label>
    <p className="muted small" style={{margin:0}}>MP3, AAC ou OGG uniquement · 3,5 Mo maximum · 2 min 30 maximum. Les images et vidéos sont refusées.</p>
    {existing&&<label style={{display:'flex',gap:8,alignItems:'center',color:'var(--paper)'}}><input type="checkbox" checked={replace} onChange={e=>setReplace(e.target.checked)}/> Je confirme remplacer l’opening déjà enregistré.</label>}
    <button type="button" onClick={submit} disabled={busy||!participant||!file}>{busy?'Envoi et enregistrement…':'Enregistrer pour ce participant'}</button>
    {error&&<p className="err" role="alert">{error}</p>}
    {success&&<p className="msg" role="status">{success}</p>}
  </div>;
}
