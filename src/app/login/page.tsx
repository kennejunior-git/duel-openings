'use client';
import { useState } from 'react';
import { KeyRound, LockKeyhole } from 'lucide-react';
type Mode = 'code' | 'password';
export default function Login() {
  const [mode,setMode] = useState<Mode>('code');
  const [code,setCode] = useState('');
  const [pseudo,setPseudo] = useState('');
  const [needPseudo,setNeed] = useState(false);
  const [err,setErr] = useState('');
  const [busy,setBusy] = useState(false);
  async function go(e: React.FormEvent) {
    e.preventDefault(); setBusy(true); setErr('');
    try {
      const r = await fetch('/api/login', { method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({code,pseudo:mode==='password'?pseudo:(needPseudo?pseudo:'')}) });
      const d = await r.json();
      if (d.ok) location.href='/';
      else if (d.needPseudo && mode==='code') setNeed(true);
      else setErr(d.error || 'Erreur.');
    } catch { setErr('Connexion impossible, réessaie.'); }
    finally { setBusy(false); }
  }
  function changeMode(next:Mode){setMode(next);setCode('');setPseudo('');setNeed(false);setErr('');}
  return <section className="page login">
    <p className="hello">BIENVENUE</p><h1>Duel Openings</h1>
    <p className="muted">Connecte-toi avec ton code d’accès ou, si tu l’as déjà configuré, avec ton pseudo et ton mot de passe personnel.</p>
    <div className="login-modes">
      <button type="button" className={mode==='code'?'active':''} onClick={()=>changeMode('code')}><KeyRound size={17}/> Code d’accès</button>
      <button type="button" className={mode==='password'?'active':''} onClick={()=>changeMode('password')}><LockKeyhole size={17}/> Mot de passe</button>
    </div>
    <form onSubmit={go}>
      {mode==='password' && <input value={pseudo} onChange={e=>setPseudo(e.target.value)} placeholder="Ton pseudo" autoComplete="username" required/>}
      <label className="login-field-label">{mode==='password'?'Mot de passe personnel':'Code envoyé par l’administrateur'}</label>
      <input value={code} onChange={e=>setCode(e.target.value)} placeholder={mode==='password'?'Ton mot de passe':'ABCD-EFGH'} autoCapitalize={mode==='code'?'characters':'none'} autoComplete={mode==='password'?'current-password':'off'} type={mode==='password'?'password':'text'} disabled={needPseudo} required/>
      {needPseudo && <input value={pseudo} onChange={e=>setPseudo(e.target.value)} placeholder="Choisis ton pseudo (24 caractères max)" maxLength={24} autoFocus required/>}
      {err && <p className="err" role="alert">{err}</p>}
      <button disabled={busy || !code || (mode==='password'&&!pseudo.trim())}>{busy?'Connexion…':'Se connecter'}</button>
    </form>
  </section>;
}
