'use client';
import { useRef,useState } from 'react';
import { Camera, Trash2, UserRound } from 'lucide-react';
export default function ProfilePhoto({initialUrl,pseudo}:{initialUrl:string|null;pseudo:string}){
 const [url,setUrl]=useState(initialUrl);const [busy,setBusy]=useState(false);const [error,setError]=useState('');const [message,setMessage]=useState('');const input=useRef<HTMLInputElement>(null);
 async function upload(file?:File){
  if(!file)return;setError('');setMessage('');
  if(!['image/jpeg','image/png','image/webp'].includes(file.type)){setError('Choisis une image JPG, PNG ou WEBP.');return;}
  if(file.size>1024*1024){setError('La photo doit peser au maximum 1 Mo.');return;}
  const fd=new FormData();fd.append('photo',file);setBusy(true);
  try{const r=await fetch('/api/profile/photo',{method:'POST',body:fd});const d=await r.json();if(!r.ok||!d.ok)throw new Error(d.error||'Envoi impossible.');setUrl(d.avatar_url);setMessage('Photo de profil mise à jour.');}
  catch(e){setError(e instanceof Error?e.message:'Envoi impossible.');}finally{setBusy(false);if(input.current)input.current.value='';}
 }
 async function remove(){
  setBusy(true);setError('');setMessage('');
  try{const r=await fetch('/api/profile/photo',{method:'DELETE'});const d=await r.json();if(!r.ok||!d.ok)throw new Error(d.error||'Suppression impossible.');setUrl(null);setMessage('Photo supprimée.');}
  catch(e){setError(e instanceof Error?e.message:'Suppression impossible.');}finally{setBusy(false);}
 }
 return <section className="photo-card">
  <div className="photo-preview">{url?<img src={url} alt={`Photo de profil de ${pseudo}`}/>:<span>{pseudo.slice(0,1).toUpperCase()||<UserRound/>}</span>}</div>
  <div className="photo-info"><b>Photo de profil</b><p>Elle sera visible dans le classement et les autres espaces où ton pseudo apparaît.</p>
   <div className="photo-actions"><button type="button" className="photo-upload" onClick={()=>input.current?.click()} disabled={busy}><Camera size={16}/>{busy?'Envoi…':url?'Changer la photo':'Ajouter une photo'}</button>{url&&<button type="button" className="photo-remove" onClick={remove} disabled={busy}><Trash2 size={16}/>Retirer</button>}</div>
   <input ref={input} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={e=>upload(e.target.files?.[0])}/>
   <small>JPG, PNG ou WEBP · 1 Mo maximum</small>{error&&<p className="err" role="alert">{error}</p>}{message&&<p className="password-success" role="status">{message}</p>}
  </div>
 </section>;
}
