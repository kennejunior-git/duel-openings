'use client';
import './admin.css';
import './duel.css';
import { useCallback, useEffect, useState } from 'react';
function isPowerOfTwo(value: number) { return Number.isSafeInteger(value) && value >= 2 && value <= 256 && Number.isInteger(Math.log2(value)); }
type I = { tournament: { name: string; jury_enabled?: boolean; status?: string } | null; finished?: boolean; round?: number | null; next_round?: number; next_opening?: number; matches?: number; open?: number; votes?: number; jury_votes?: number; jury_required?: number; closes_at?: string | null; participants?: number; complete_participants?: number; ready_participants?: number; jurors?: number; openings?: Record<string, number> };
export default function AdminRounds() {
  const [i, setI] = useState<I | null>(null);
  const [minutes, setMinutes] = useState(15);
  const [confirm, setConfirm] = useState(false);
  const [resetConfirm, setResetConfirm] = useState(false);
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);
  const [now, setNow] = useState(Date.now());
  const load = useCallback(async () => {
    try { const r = await fetch('/api/admin/rounds', { cache: 'no-store' }); if (r.ok) setI(await r.json()); else setMsg('Impossible de charger les combats.'); }
    catch { setMsg('Connexion impossible.'); }
  }, []);
  useEffect(() => { load(); }, [load]);
  useEffect(() => { const timer = setInterval(() => setNow(Date.now()), 1000); return () => clearInterval(timer); }, []);
  async function go(body: object, ok: (j: any) => string) {
    setBusy(true); setMsg('');
    try {
      const r = await fetch('/api/admin/rounds', { method: 'POST', body: JSON.stringify(body) });
      const j = await r.json();
      setMsg(r.ok ? ok(j) : j.error || 'Erreur.'); load();
    } catch { setMsg('Connexion impossible.'); } finally { setBusy(false); setConfirm(false); setResetConfirm(false); }
  }
  return (
    <section className="rounds">
      <h2>Combats</h2>
      {msg && <p className="msg" role="status">{msg}</p>}
      {!i && <p className="muted">Chargement…</p>}
      {i && <div className="stat"><b>{i.tournament ? 'Préparation du tournoi en cours' : 'Préparation du prochain tournoi'}</b>{!i.tournament && <p className="muted small">Aucun tournoi n’est actuellement ouvert aux envois. Les compteurs d’openings se rempliront lorsque tu passeras un nouveau tournoi au statut « Envoi des openings ».</p>}<p className="muted small">Participants inscrits : {i.participants ?? 0} · Avec au moins 1 opening : {i.ready_participants ?? 0} · Avec 3 openings : {i.complete_participants ?? 0}</p><p className="muted small">Openings reçus : n°1 {i.openings?.['1'] ?? 0} · n°2 {i.openings?.['2'] ?? 0} · n°3 {i.openings?.['3'] ?? 0} · n°4 {i.openings?.['4'] ?? 0} · n°5 {i.openings?.['5'] ?? 0}</p>{i.tournament?.jury_enabled && <p className="muted small">Jurés inscrits : {i.jurors ?? 0} · un nombre impair est obligatoire.</p>}{!isPowerOfTwo(i.participants ?? 0) && <p className="err small">Effectif invalide : il faut un nombre de participants égal à une puissance de 2 (2, 4, 8, 16, 32, 64, 128 ou 256).</p>}{(i.ready_participants ?? 0) < (i.participants ?? 0) && <p className="err small">Chaque participant doit envoyer au moins un opening. Il en manque à {Math.max(0, (i.participants ?? 0) - (i.ready_participants ?? 0))} participant(s).</p>}{i.tournament?.jury_enabled ? ((i.jurors ?? 0) < 1 || (i.jurors ?? 0) % 2 === 0 ? <p className="err small">Le jury doit compter 1, 3, 5, 7… jurés actifs.</p> : <p className="muted small">Effectif du jury valide.</p>) : <p className="muted small">Jury désactivé pour ce tournoi : aucun juré n’est requis.</p>}</div>}
      {i && !i.tournament && <p className="muted">Passe un tournoi au statut « Envoi des openings » ou « En cours » pour lancer les combats.</p>}{i?.tournament && i.finished && <div className="stat"><b>Tournoi terminé</b><p className="muted small">Tous les combats sont clôturés. Tu peux consulter le tableau final ou réinitialiser les combats si tu dois recommencer ce tournoi.</p></div>}
      {i?.tournament && !i.finished && (i.open ?? 0) > 0 && (
        <div className="stat">
          <p><b>Tour {i.round}</b> en cours · {i.matches} combats · {i.votes} votes</p>
          {i.closes_at && <p className="muted small">Fin du vote : {new Date(i.closes_at).toLocaleString('fr-FR', { dateStyle: 'medium', timeStyle: 'short' })}</p>}
          <p className="muted small">À la fin du compte à rebours, les votes sont bloqués. Chaque juré doit avoir voté dans chaque combat avant la clôture. En cas d’égalité, le jury effectue ensuite un vote de départage.</p>
          {i.tournament.jury_enabled && <p className="muted small">🗳️ Votes du jury : {i.jury_votes ?? 0} / {i.jury_required ?? 0} sur l’ensemble des combats.</p>}
          <button type="button" className={confirm ? 'danger' : ''} disabled={busy || (!!i.closes_at && Date.parse(i.closes_at) > now) || (!!i.tournament.jury_enabled && (i.jury_votes ?? 0) < (i.jury_required ?? 0))} onClick={() => (confirm ? go({ action: 'close' }, j => (j.finished ? 'Tournoi terminé !' : `Tour ${j.round} clôturé.`)) : setConfirm(true))}>{busy ? '…' : i.closes_at && Date.parse(i.closes_at) > now ? 'Votes en cours…' : i.tournament.jury_enabled && (i.jury_votes ?? 0) < (i.jury_required ?? 0) ? 'En attente du jury…' : confirm ? 'Touche encore pour clôturer' : 'Clôturer maintenant'}</button>
        </div>
      )}
      {i?.tournament && !i.finished && (i.open ?? 0) === 0 && (
        <div className="stat">
          <p>Prêt pour {i.next_opening === 4 ? <b>les demi-finales</b> : i.next_opening === 5 ? <b>la finale et la petite finale</b> : <>le <b>tour {i.next_round}</b></>} (opening n°{i.next_opening}).</p>
          <div className="seg" role="group" aria-label="Durée du vote en minutes">
            {[5, 15, 30, 60].map(m => <button key={m} type="button" className={minutes === m ? 'on' : ''} aria-pressed={minutes === m} onClick={() => setMinutes(m)}>{m} min</button>)}
          </div>
          <button type="button" disabled={busy || !isPowerOfTwo(i.participants ?? 0) || (i.ready_participants ?? 0) < (i.participants ?? 0) || (i.next_opening === 4 && ((i.openings?.['4'] ?? 0) < 4 || (i.openings?.['5'] ?? 0) < 4)) || (!!i.tournament?.jury_enabled && ((i.jurors ?? 0) < 1 || (i.jurors ?? 0) % 2 === 0))} onClick={() => go({ action: 'start', minutes }, j => j.finished ? 'Tournoi terminé automatiquement après les forfaits.' : `Tour ${j.round} lancé : ${j.matches} combats.`)}>{busy ? '…' : `Lancer le tour ${i.next_round}`}</button>
          <p className="muted small">Pour les demi-finales, les quatre qualifiés doivent chacun envoyer les openings n°4 et n°5. L’opening n°4 sert aux demi-finales ; l’opening n°5 sert à la finale et au match pour la troisième place. Si un participant n’a pas envoyé l’opening correspondant au duel, son adversaire gagne automatiquement par forfait. Le tableau doit compter une puissance de 2 de participants (2, 4, 8, 16, 32, 64, 128, 256…) et, si le jury est activé, il doit compter un nombre impair de membres inscrits.</p>
        </div>
      )}
      {i?.tournament && (
        <div className="stat reset-stat">
          <p><b>Recommencer les combats</b></p>
          <p className="muted small">Efface les combats, votes et points de ce tournoi. Les participants, codes et openings sont conservés. Cette action est irréversible.</p>
          <button type="button" className="danger" disabled={busy} onClick={() => resetConfirm ? go({ action: 'reset' }, j => `Réinitialisation terminée : ${j.removed_matches} combats supprimés. Le prochain lancement sera le tour 1.`) : setResetConfirm(true)}>{busy ? '…' : resetConfirm ? 'Confirmer la réinitialisation' : 'Réinitialiser les combats'}</button>
          {resetConfirm && <button type="button" className="ghost" disabled={busy} onClick={() => setResetConfirm(false)}>Annuler</button>}
        </div>
      )}
    </section>
  );
}