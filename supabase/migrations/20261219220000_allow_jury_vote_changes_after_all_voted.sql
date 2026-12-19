create table if not exists public.jury_vote_change_history (
  id uuid primary key default gen_random_uuid(),
  vote_id uuid not null,
  match_id uuid not null,
  code_id uuid not null,
  old_entry_id uuid not null,
  new_entry_id uuid not null,
  changed_at timestamptz not null default now()
);

create or replace function public.audit_jury_vote_change()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if old.entry_id is distinct from new.entry_id
     and exists (select 1 from public.codes c where c.id=old.code_id and c.role='jury') then
    insert into public.jury_vote_change_history(vote_id,match_id,code_id,old_entry_id,new_entry_id)
    values(old.id,old.match_id,old.code_id,old.entry_id,new.entry_id);
  end if;
  return new;
end
$$;

drop trigger if exists votes_audit_jury_change on public.votes;
create trigger votes_audit_jury_change
before update of entry_id on public.votes
for each row execute function public.audit_jury_vote_change();

create or replace function public.app_vote(p_code_id uuid, p_match_id uuid, p_entry_id uuid)
returns void language plpgsql security definer set search_path to ''
as $$
declare
  c public.codes%rowtype;
  m public.matches%rowtype;
  t public.tournaments%rowtype;
  jury_total integer;
  jury_done integer;
  existing_vote boolean;
begin
  select * into c from public.codes where id=p_code_id and active=true;
  select * into m from public.matches where id=p_match_id for update;
  if c.id is null or m.id is null or m.winner is not null then raise exception 'Vote refusé'; end if;
  select * into t from public.tournaments where id=m.tournament_id;
  if p_entry_id not in (m.entry_a,m.entry_b) then raise exception 'Choix invalide'; end if;
  if c.role='admin'
     or (c.role='participant' and exists(select 1 from public.entries where code_id=c.id and id in (m.entry_a,m.entry_b)))
     or c.role not in ('participant','voter','jury') then raise exception 'Vote non autorisé'; end if;

  select exists(select 1 from public.votes where match_id=m.id and code_id=c.id) into existing_vote;

  if c.role='jury' then
    if not t.jury_enabled then raise exception 'Vote du jury désactivé'; end if;
    if now() > m.closes_at and not existing_vote then
      select count(*) into jury_total from public.codes where role='jury' and active;
      select count(*) into jury_done from public.votes v join public.codes cc on cc.id=v.code_id
      where v.match_id=m.id and cc.role='jury' and cc.active;
      if jury_total=0 or jury_done >= jury_total then raise exception 'Vote du jury définitivement clôturé'; end if;
    end if;
    if existing_vote then
      update public.votes set entry_id=p_entry_id,created_at=now() where match_id=m.id and code_id=c.id;
    else
      if now() > m.closes_at then raise exception 'Délai dépassé'; end if;
      insert into public.votes(match_id,code_id,entry_id) values(m.id,c.id,p_entry_id);
    end if;
    return;
  end if;

  if existing_vote then
    if now() > m.closes_at then raise exception 'Délai dépassé'; end if;
    update public.votes set entry_id=p_entry_id,created_at=now() where match_id=m.id and code_id=c.id;
    return;
  end if;
  if now() > m.closes_at then raise exception 'Délai dépassé'; end if;
  insert into public.votes(match_id,code_id,entry_id) values(m.id,c.id,p_entry_id);
end
$$;

do $$
declare
  fn text;
  old_expr text := $old$and (select count(*) from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id and cc.role='jury' and cc.active)
          < (select count(*) from public.codes cc where cc.role='jury' and cc.active))$old$;
  new_expr text := $new$and (exists(select 1 from public.votes mine where mine.match_id=m.id and mine.code_id=c.id)
          or (select count(*) from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id and cc.role='jury' and cc.active)
          < (select count(*) from public.codes cc where cc.role='jury' and cc.active)))$new$;
begin
  fn := pg_get_functiondef('public.app_duel(uuid)'::regprocedure);
  if position(old_expr in fn)=0 then
    raise exception 'Impossible de mettre à jour la disponibilité de modification du vote jury';
  end if;
  execute replace(fn,old_expr,new_expr);
end
$$;

-- Réouverture ciblée du combat 3 du tour 3 : aucune autre rencontre n'est modifiée.
do $$
declare
  m public.matches%rowtype;
  winner_code uuid;
begin
  select * into m from public.matches where id='685ebd66-de6e-4bbe-9753-4c912eef019e' for update;
  if m.id is null then raise exception 'Combat cible introuvable'; end if;
  if m.winner is not null then
    select code_id into winner_code from public.entries where id=m.winner;
    update public.points
      set total=total-1, updated_at=now()
      where tournament_id=m.tournament_id and code_id=winner_code and total >= 1;
    if not found then raise exception 'Point de victoire à rétablir introuvable'; end if;
    update public.matches set winner=null, decided_by=null where id=m.id;
  end if;
end
$$;
