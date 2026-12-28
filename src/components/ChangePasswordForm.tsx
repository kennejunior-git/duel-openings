'use client';
import { useState } from 'react';
import { LockKeyhole, ShieldCheck } from 'lucide-react';
export default function ChangePasswordForm(){
 const [currentSecret,setCurrentSecret]=useState('');
 const [newPassword,setNewPassword]=useState('');
 const [confirm,setConfirm]=useState('');
 const [busy,setBusy]=useState(false);
 const [message,setMessage]=useState('');
 const [error,setError]=useState('');
 async function submit(e:React.FormEvent){
  e.preventDefault();setError('');setMessage('');
  if(newPassword!==confirm){setError('Les deux nouveaux mots de passe ne correspondent pas.');return;}
  if(newPassword.length<8){setError('Choisis au moins 8 caractères.');return;}
  setBusy(true);
  try{
   const r=await fetch('/api/profile/password',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({currentSecret,newPassword})});
   const d=await r.json();
   if(!r.ok||!d.ok){setError(d.error||'Modification impossible.');return;}
   setCurrentSecret('');setNewPassword('');setConfirm('');
   setMessage('Ton mot de passe personnel a été enregistré. Tu pourras désormais te connecter avec ton pseudo et ce mot de passe.');
  }catch{setError('Connexion impossible. Réessaie.');}
  finally{setBusy(false);}
 }
 return <section className="password-card">
  <div className="password-card-heading"><span><LockKeyhole size={20}/></span><div><h2>Mon mot de passe personnel</h2><p>Remplace ton code d’accès par un mot de passe que tu choisis.</p></div></div>
  <form onSubmit={submit} className="password-form">
   <label>Code d’accès actuel ou mot de passe actuel<input type="password" autoComplete="current-password" value={currentSecret} onChange={e=>setCurrentSecret(e.target.value)} required placeholder="Saisis ton identifiant actuel"/></label>
   <label>Nouveau mot de passe<input type="password" autoComplete="new-password" minLength={8} maxLength={128} value={newPassword} onChange={e=>setNewPassword(e.target.value)} required placeholder="8 caractères minimum"/></label>
   <label>Confirmer le nouveau mot de passe<input type="password" autoComplete="new-password" minLength={8} maxLength={128} value={confirm} onChange={e=>setConfirm(e.target.value)} required placeholder="Répète le mot de passe"/></label>
   {error&&<p className="err" role="alert">{error}</p>}
   {message&&<p className="password-success" role="status"><ShieldCheck size={17}/>{message}</p>}
   <button type="submit" disabled={busy||!currentSecret||!newPassword||!confirm}>{busy?'Enregistrement…':'Enregistrer mon mot de passe'}</button>
  </form>
  <p className="password-note">Après l’enregistrement, ton ancien code ne fonctionnera plus pour te connecter. Utilise ton pseudo et ton nouveau mot de passe.</p>
 </section>;
}
