CREATE OR REPLACE FUNCTION public.app_vote(p_code_id uuid, p_match_id uuid, p_entry_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare c public.codes%rowtype; m public.matches%rowtype; t public.tournaments%rowtype;
declare jury_total integer; jury_done integer;
begin
 select * into c from public.codes where id=p_code_id and active=true;
 select * into m from public.matches where id=p_match_id for update;
 if c.id is null or m.id is null or m.winner is not null then raise exception 'Vote refusé'; end if;
 select * into t from public.tournaments where id=m.tournament_id;
 if p_entry_id not in (m.entry_a,m.entry_b) then raise exception 'Choix invalide'; end if;
 if c.role='admin' or (c.role='participant' and exists(select 1 from public.entries where code_id=c.id and id in (m.entry_a,m.entry_b)))
    or c.role not in ('participant','voter','jury') then raise exception 'Vote non autorisé'; end if;
 if exists(select 1 from public.votes where match_id=m.id and code_id=c.id) then
   if c.role='jury' then raise exception 'Vote du jury déjà enregistré et immuable'; end if;
   if now() > m.closes_at then raise exception 'Délai dépassé'; end if;
   update public.votes set entry_id=p_entry_id,created_at=now() where match_id=m.id and code_id=c.id;
   return;
 end if;
 if now() > m.closes_at then
   if c.role <> 'jury' or not t.jury_enabled then raise exception 'Délai dépassé'; end if;
   select count(*) into jury_total from public.codes where role='jury' and active;
   select count(*) into jury_done from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id and cc.role='jury' and cc.active;
   if jury_total=0 or jury_done >= jury_total then raise exception 'Jury clôturé'; end if;
 end if;
 insert into public.votes(match_id,code_id,entry_id) values(m.id,c.id,p_entry_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.app_admin_close_round(p_admin_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  m public.matches%rowtype;
  v_round integer; v_matches integer; v_open integer; v_jurors integer;
  v_jury_votes integer; v_jury_required integer;
  v_pub_a integer; v_pub_b integer; v_jury_a integer; v_jury_b integer;
  v_pub_total integer; v_jury_total integer; v_tie_a integer; v_tie_b integer; v_tie_total integer;
  v_score_a numeric; v_score_b numeric; v_winner uuid; v_decided_by text;
  v_winners uuid[] := array[]::uuid[]; v_winner_count integer; v_finished boolean := false;
begin
  if not exists(select 1 from public.codes where id=p_admin_id and active and role='admin') then raise exception 'Admin requis'; end if;
  select * into t from public.tournaments where status='live' order by created_at desc limit 1 for update;
  if not found then raise exception 'Aucun tournoi en cours'; end if;
  select coalesce(max(round),0) into v_round from public.matches where tournament_id=t.id;
  select count(*) into v_matches from public.matches where tournament_id=t.id and round=v_round;
  select count(*) into v_open from public.matches where tournament_id=t.id and round=v_round and winner is null;
  if v_matches=0 or v_open=0 then raise exception 'Aucun combat à clôturer'; end if;
  if exists(select 1 from public.matches where tournament_id=t.id and round=v_round and winner is null and closes_at>now()) then raise exception 'Le temps de vote n’est pas encore terminé'; end if;
  if t.jury_enabled then
    select count(*) into v_jurors from public.codes where role='jury' and active;
    if v_jurors<1 or mod(v_jurors,2)=0 then raise exception 'Le jury activé doit compter un nombre impair de jurés actifs'; end if;
    select count(*) into v_jury_votes from public.votes v join public.matches mm on mm.id=v.match_id join public.codes cc on cc.id=v.code_id
    where mm.tournament_id=t.id and mm.round=v_round and mm.winner is null and cc.role='jury' and cc.active;
    v_jury_required:=v_jurors*v_open;
    if v_jury_votes<v_jury_required then raise exception 'Votes du jury incomplets : % sur %',v_jury_votes,v_jury_required; end if;
  end if;
  for m in select * from public.matches where tournament_id=t.id and round=v_round and winner is null order by n for update loop
    select count(*) filter(where cc.active and cc.role<>'jury' and v.entry_id=m.entry_a),
      count(*) filter(where cc.active and cc.role<>'jury' and v.entry_id=m.entry_b),
      count(*) filter(where cc.active and cc.role='jury' and v.entry_id=m.entry_a),
      count(*) filter(where cc.active and cc.role='jury' and v.entry_id=m.entry_b)
    into v_pub_a,v_pub_b,v_jury_a,v_jury_b from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id;
    v_pub_total:=v_pub_a+v_pub_b; v_jury_total:=v_jury_a+v_jury_b;
    if t.jury_enabled then
      v_score_a:=coalesce(v_pub_a::numeric/nullif(v_pub_total,0),0)+coalesce(v_jury_a::numeric/nullif(v_jury_total,0),0);
      v_score_b:=coalesce(v_pub_b::numeric/nullif(v_pub_total,0),0)+coalesce(v_jury_b::numeric/nullif(v_jury_total,0),0);
      if v_score_a>v_score_b then v_winner:=m.entry_a; v_decided_by:='pondere';
      elsif v_score_b>v_score_a then v_winner:=m.entry_b; v_decided_by:='pondere';
      else
        select count(*) filter(where j.entry_id=m.entry_a),count(*) filter(where j.entry_id=m.entry_b),count(*)
        into v_tie_a,v_tie_b,v_tie_total from public.jury_tiebreak_votes j join public.codes jc on jc.id=j.code_id
        where j.match_id=m.id and jc.role='jury' and jc.active;
        if v_tie_total<v_jurors then raise exception 'Départage du jury incomplet pour le combat % : % sur %',m.n,v_tie_total,v_jurors;
        elsif v_tie_a>v_tie_b then v_winner:=m.entry_a; v_decided_by:='jury';
        elsif v_tie_b>v_tie_a then v_winner:=m.entry_b; v_decided_by:='jury';
        else raise exception 'Le vote de départage du jury est à égalité pour le combat % ; vérifiez le nombre impair de jurés actifs',m.n; end if;
      end if;
    else
      if v_pub_a>v_pub_b then v_winner:=m.entry_a; v_decided_by:='votes';
      elsif v_pub_b>v_pub_a then v_winner:=m.entry_b; v_decided_by:='votes';
      else raise exception 'Égalité sans jury activé pour le combat % : activez un jury pour départager',m.n; end if;
    end if;
    update public.matches set winner=v_winner,decided_by=v_decided_by where id=m.id;
    v_winners:=array_append(v_winners,v_winner);
  end loop;
  insert into public.points(tournament_id,code_id,total,updated_at)
  select t.id,e.code_id,count(*)::integer,now() from unnest(v_winners) as picked(entry_id) join public.entries e on e.id=picked.entry_id group by e.code_id
  on conflict(tournament_id,code_id) do update set total=public.points.total+excluded.total,updated_at=now();
  select count(distinct e.code_id) into v_winner_count from public.matches mm join public.entries e on e.id=mm.winner
  where mm.tournament_id=t.id and mm.round=v_round and mm.winner is not null;
  if v_winner_count=1 then update public.tournaments set status='done' where id=t.id; v_finished:=true; end if;
  return jsonb_build_object('round',v_round,'matches',v_open,'finished',v_finished,'winners',v_winner_count);
end
$function$;
