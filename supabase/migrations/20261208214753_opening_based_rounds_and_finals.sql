CREATE OR REPLACE FUNCTION public.app_admin_start_round(p_admin_id uuid, p_minutes integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  v_current_round integer;
  v_next_round integer;
  v_opening integer;
  v_participants integer;
  v_ready integer;
  v_check integer;
  v_jurors integer;
  v_previous_matches integer;
  v_previous_open integer;
  v_previous_winners integer;
  v_missing_pairs integer;
  v_final_ready integer;
  v_matches integer;
  v_open_matches integer;
  v_distinct_winners integer;
  v_finished boolean := false;
begin
  if not exists (
    select 1 from public.codes
    where id = p_admin_id and active and role = 'admin'
  ) then
    raise exception 'Admin requis';
  end if;

  if p_minutes is null or p_minutes < 1 or p_minutes > 10080 then
    raise exception 'Durée de vote invalide';
  end if;

  select * into t
  from public.tournaments
  where status in ('upload', 'live')
  order by created_at desc
  limit 1
  for update;

  if not found then
    raise exception 'Aucun tournoi ouvert aux combats';
  end if;

  select coalesce(max(round), 0) into v_current_round
  from public.matches
  where tournament_id = t.id;

  if v_current_round = 0 then
    select count(*) into v_participants
    from public.codes
    where role = 'participant' and active;

    v_check := v_participants;
    while v_check > 1 and mod(v_check, 2) = 0 loop
      v_check := v_check / 2;
    end loop;

    if v_participants < 2 or v_participants > 256 or v_check <> 1 then
      raise exception 'Le nombre de participants doit être une puissance de 2 comprise entre 2 et 256';
    end if;

    select count(distinct e.code_id) into v_ready
    from public.entries e
    join public.codes c on c.id = e.code_id
    where e.tournament_id = t.id
      and e.position = 1
      and c.role = 'participant'
      and c.active;

    if v_ready <> v_participants then
      raise exception 'Chaque participant actif doit envoyer son opening n°1 avant le lancement';
    end if;

    if t.jury_enabled then
      select count(*) into v_jurors
      from public.codes
      where role = 'jury' and active;

      if v_jurors < 1 or mod(v_jurors, 2) = 0 then
        raise exception 'Le jury activé doit compter un nombre impair de jurés actifs';
      end if;
    end if;

    with ranked as (
      select e.id as entry_id,
        row_number() over (order by random()) as rn
      from public.codes c
      join public.entries e on e.code_id = c.id
      where c.role = 'participant'
        and c.active
        and e.tournament_id = t.id
        and e.position = 1
    ),
    paired as (
      select a.rn, a.entry_id as entry_a, b.entry_id as entry_b
      from ranked a
      join ranked b on b.rn = a.rn + 1
      where mod(a.rn, 2) = 1
    )
    insert into public.matches(tournament_id, round, n, entry_a, entry_b, closes_at, phase)
    select
      t.id,
      1,
      ((rn + 1) / 2)::integer,
      entry_a,
      entry_b,
      now() + make_interval(mins => p_minutes),
      'knockout'
    from paired;

    update public.tournaments
    set status = 'live'
    where id = t.id and status = 'upload';

    v_next_round := 1;
    v_opening := 1;
  else
    select count(*) into v_previous_matches
    from public.matches
    where tournament_id = t.id and round = v_current_round;

    select count(*) into v_previous_open
    from public.matches
    where tournament_id = t.id and round = v_current_round and winner is null;

    if v_previous_matches = 0 or v_previous_open > 0 then
      raise exception 'Tous les combats du tour précédent doivent être terminés';
    end if;

    select count(*) into v_previous_winners
    from public.matches
    where tournament_id = t.id and round = v_current_round and winner is not null;

    if v_previous_winners = 1 then
      update public.tournaments set status = 'done' where id = t.id;
      return jsonb_build_object(
        'round', v_current_round,
        'matches', 0,
        'opening', least(v_current_round, 3),
        'finished', true
      );
    end if;

    if v_previous_winners < 2 or mod(v_previous_winners, 2) <> 0 then
      raise exception 'Le tableau précédent ne produit pas un nombre pair de qualifiés';
    end if;

    v_next_round := v_current_round + 1;
    if v_next_round > 8 then
      raise exception 'La limite de 8 tours du tableau est atteinte';
    end if;

    v_opening := ((v_next_round - 1) % 3) + 1;

    if t.jury_enabled then
      select count(*) into v_jurors
      from public.codes
      where role = 'jury' and active;

      if v_jurors < 1 or mod(v_jurors, 2) = 0 then
        raise exception 'Le jury activé doit compter un nombre impair de jurés actifs';
      end if;
    end if;


    if v_previous_matches = 2 and v_previous_winners = 2 then
      with semifinalists as (
        select winner_final.id as final_entry, loser_final.id as small_entry,
          row_number() over (order by m.n) as rn
        from public.matches m
        join public.entries winner_entry on winner_entry.id = m.winner
        join public.entries loser_entry on loser_entry.id =
          case when m.winner = m.entry_a then m.entry_b else m.entry_a end
        left join public.entries winner_final
          on winner_final.tournament_id = t.id and winner_final.code_id = winner_entry.code_id and winner_final.position = 4
        left join public.entries loser_final
          on loser_final.tournament_id = t.id and loser_final.code_id = loser_entry.code_id and loser_final.position = 4
        where m.tournament_id = t.id and m.round = v_current_round and m.phase = 'knockout'
      )
      select count(*) into v_final_ready
      from semifinalists where final_entry is null or small_entry is null;

      if v_final_ready > 0 then
        raise exception 'Les quatre participants doivent déposer leur opening n°4 avant la finale et la petite finale';
      end if;

      with semifinalists as (
        select winner_final.id as final_entry, loser_final.id as small_entry,
          row_number() over (order by m.n) as rn
        from public.matches m
        join public.entries winner_entry on winner_entry.id = m.winner
        join public.entries loser_entry on loser_entry.id =
          case when m.winner = m.entry_a then m.entry_b else m.entry_a end
        join public.entries winner_final
          on winner_final.tournament_id = t.id and winner_final.code_id = winner_entry.code_id and winner_final.position = 4
        join public.entries loser_final
          on loser_final.tournament_id = t.id and loser_final.code_id = loser_entry.code_id and loser_final.position = 4
        where m.tournament_id = t.id and m.round = v_current_round and m.phase = 'knockout'
      ),
      paired as (
        select a.final_entry as entry_a, b.final_entry as entry_b
        from semifinalists a join semifinalists b on b.rn = a.rn + 1
        where a.rn = 1
      )
      insert into public.matches(tournament_id, round, n, entry_a, entry_b, closes_at, phase)
      select t.id, v_next_round, 1, entry_a, entry_b, now() + make_interval(mins => p_minutes), 'grand_final'
      from paired;

      with semifinalists as (
        select winner_final.id as final_entry, loser_final.id as small_entry,
          row_number() over (order by m.n) as rn
        from public.matches m
        join public.entries winner_entry on winner_entry.id = m.winner
        join public.entries loser_entry on loser_entry.id =
          case when m.winner = m.entry_a then m.entry_b else m.entry_a end
        join public.entries winner_final
          on winner_final.tournament_id = t.id and winner_final.code_id = winner_entry.code_id and winner_final.position = 4
        join public.entries loser_final
          on loser_final.tournament_id = t.id and loser_final.code_id = loser_entry.code_id and loser_final.position = 4
        where m.tournament_id = t.id and m.round = v_current_round and m.phase = 'knockout'
      ),
      paired as (
        select a.small_entry as entry_a, b.small_entry as entry_b
        from semifinalists a join semifinalists b on b.rn = a.rn + 1
        where a.rn = 1
      )
      insert into public.matches(tournament_id, round, n, entry_a, entry_b, closes_at, phase)
      select t.id, v_next_round, 2, entry_a, entry_b, now() + make_interval(mins => p_minutes), 'small_final'
      from paired;

      return jsonb_build_object('round',v_next_round,'matches',2,'opening',4,'finished',false,'stage','finals');
    end if;

    with ranked as (
      select
        m.n,
        m.winner as previous_entry_id,
        previous_entry.code_id,
        current_entry.id as current_entry_id,
        row_number() over (order by m.n) as rn
      from public.matches m
      join public.entries previous_entry on previous_entry.id = m.winner
      left join public.entries current_entry
        on current_entry.tournament_id = t.id
        and current_entry.code_id = previous_entry.code_id
        and current_entry.position = v_opening
      where m.tournament_id = t.id
        and m.round = v_current_round
        and m.winner is not null
    ),
    paired as (
      select
        a.rn,
        a.previous_entry_id as previous_a,
        b.previous_entry_id as previous_b,
        a.current_entry_id as current_a,
        b.current_entry_id as current_b
      from ranked a
      join ranked b on b.rn = a.rn + 1
      where mod(a.rn, 2) = 1
    )
    select count(*) into v_missing_pairs
    from paired
    where current_a is null and current_b is null;

    if v_missing_pairs > 0 then
      raise exception 'Deux qualifiés opposés n’ont pas envoyé l’opening n°%. Au moins un des deux doit le fournir.', v_opening;
    end if;

    with ranked as (
      select
        m.n,
        m.winner as previous_entry_id,
        previous_entry.code_id,
        current_entry.id as current_entry_id,
        row_number() over (order by m.n) as rn
      from public.matches m
      join public.entries previous_entry on previous_entry.id = m.winner
      left join public.entries current_entry
        on current_entry.tournament_id = t.id
        and current_entry.code_id = previous_entry.code_id
        and current_entry.position = v_opening
      where m.tournament_id = t.id
        and m.round = v_current_round
        and m.winner is not null
    ),
    paired as (
      select
        a.rn,
        a.previous_entry_id as previous_a,
        b.previous_entry_id as previous_b,
        a.current_entry_id as current_a,
        b.current_entry_id as current_b
      from ranked a
      join ranked b on b.rn = a.rn + 1
      where mod(a.rn, 2) = 1
    )
    insert into public.matches(
      tournament_id, round, n, entry_a, entry_b, closes_at, winner, decided_by, phase
    )
    select
      t.id,
      v_next_round,
      ((rn + 1) / 2)::integer,
      coalesce(current_a, previous_a),
      coalesce(current_b, previous_b),
      case
        when current_a is null or current_b is null then now()
        else now() + make_interval(mins => p_minutes)
      end,
      case
        when current_a is null then current_b
        when current_b is null then current_a
        else null
      end,
      case
        when current_a is null or current_b is null then 'forfait'
        else null
      end,
      'knockout'
    from paired;

    insert into public.points(tournament_id, code_id, total, updated_at)
    select t.id, e.code_id, count(*)::integer, now()
    from public.matches m
    join public.entries e on e.id = m.winner
    where m.tournament_id = t.id
      and m.round = v_next_round
      and m.decided_by = 'forfait'
    group by e.code_id
    on conflict (tournament_id, code_id)
    do update set total = public.points.total + excluded.total, updated_at = now();
  end if;

  select count(*) into v_matches
  from public.matches
  where tournament_id = t.id and round = v_next_round;

  select count(*) into v_open_matches
  from public.matches
  where tournament_id = t.id and round = v_next_round and winner is null;

  select count(distinct e.code_id) into v_distinct_winners
  from public.matches m
  join public.entries e on e.id = m.winner
  where m.tournament_id = t.id and m.round = v_next_round and m.winner is not null;

  if v_open_matches = 0 and v_distinct_winners = 1 then
    update public.tournaments set status = 'done' where id = t.id;
    v_finished := true;
  end if;

  return jsonb_build_object(
    'round', v_next_round,
    'matches', v_matches,
    'opening', v_opening,
    'finished', v_finished
  );
end
$function$;


CREATE OR REPLACE FUNCTION public.app_admin_close_round(p_admin_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  m public.matches%rowtype;
  v_round integer;
  v_matches integer;
  v_open integer;
  v_jurors integer;
  v_jury_votes integer;
  v_jury_required integer;
  v_pub_a integer;
  v_pub_b integer;
  v_jury_a integer;
  v_jury_b integer;
  v_pub_total integer;
  v_jury_total integer;
  v_tie_a integer;
  v_tie_b integer;
  v_tie_total integer;
  v_score_a numeric;
  v_score_b numeric;
  v_winner uuid;
  v_decided_by text;
  v_winners uuid[] := array[]::uuid[];
  v_winner_count integer;
  v_finished boolean := false;
begin
  if not exists (select 1 from public.codes where id=p_admin_id and active and role='admin') then
    raise exception 'Admin requis';
  end if;
  select * into t from public.tournaments where status='live' order by created_at desc limit 1 for update;
  if not found then raise exception 'Aucun tournoi en cours'; end if;
  select coalesce(max(round),0) into v_round from public.matches where tournament_id=t.id;
  select count(*) into v_matches from public.matches where tournament_id=t.id and round=v_round;
  select count(*) into v_open from public.matches where tournament_id=t.id and round=v_round and winner is null;
  if v_matches=0 or v_open=0 then raise exception 'Aucun combat à clôturer'; end if;
  if exists(select 1 from public.matches where tournament_id=t.id and round=v_round and winner is null and closes_at>now()) then
    raise exception 'Le temps de vote n’est pas encore terminé';
  end if;
  if t.jury_enabled then
    select count(*) into v_jurors from public.codes where role='jury' and active;
    if v_jurors<1 or mod(v_jurors,2)=0 then raise exception 'Le jury activé doit compter un nombre impair de jurés actifs'; end if;
    select count(*) into v_jury_votes
    from public.votes v join public.matches mm on mm.id=v.match_id join public.codes cc on cc.id=v.code_id
    where mm.tournament_id=t.id and mm.round=v_round and mm.winner is null and cc.role='jury' and cc.active;
    v_jury_required:=v_jurors*v_open;
    if v_jury_votes<v_jury_required then raise exception 'Votes du jury incomplets : % sur %',v_jury_votes,v_jury_required; end if;
  end if;
  for m in select * from public.matches where tournament_id=t.id and round=v_round and winner is null order by n for update loop
    select
      count(*) filter(where cc.active and cc.role<>'jury' and v.entry_id=m.entry_a),
      count(*) filter(where cc.active and cc.role<>'jury' and v.entry_id=m.entry_b),
      count(*) filter(where cc.active and cc.role='jury' and v.entry_id=m.entry_a),
      count(*) filter(where cc.active and cc.role='jury' and v.entry_id=m.entry_b)
    into v_pub_a,v_pub_b,v_jury_a,v_jury_b
    from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id;
    v_pub_total:=v_pub_a+v_pub_b;
    v_jury_total:=v_jury_a+v_jury_b;
    if t.jury_enabled then
      v_score_a:=coalesce(v_pub_a::numeric/nullif(v_pub_total,0),0)+coalesce(v_jury_a::numeric/nullif(v_jury_total,0),0);
      v_score_b:=coalesce(v_pub_b::numeric/nullif(v_pub_total,0),0)+coalesce(v_jury_b::numeric/nullif(v_jury_total,0),0);
      if v_score_a>v_score_b then v_winner:=m.entry_a; v_decided_by:='pondere';
      elsif v_score_b>v_score_a then v_winner:=m.entry_b; v_decided_by:='pondere';
      else
        select count(*) filter(where j.entry_id=m.entry_a),count(*) filter(where j.entry_id=m.entry_b),count(*)
        into v_tie_a,v_tie_b,v_tie_total
        from public.jury_tiebreak_votes j join public.codes jc on jc.id=j.code_id
        where j.match_id=m.id and jc.role='jury' and jc.active;
        if v_tie_total<v_jurors then
          raise exception 'Départage du jury incomplet pour le combat % : % sur %',m.n,v_tie_total,v_jurors;
        elsif v_tie_a>v_tie_b then v_winner:=m.entry_a; v_decided_by:='jury';
        elsif v_tie_b>v_tie_a then v_winner:=m.entry_b; v_decided_by:='jury';
        else raise exception 'Le vote de départage du jury est à égalité pour le combat % ; vérifiez le nombre impair de jurés actifs',m.n;
        end if;
      end if;
    else
      if v_pub_a>v_pub_b then v_winner:=m.entry_a; v_decided_by:='votes';
      elsif v_pub_b>v_pub_a then v_winner:=m.entry_b; v_decided_by:='votes';
      else raise exception 'Égalité sans jury activé pour le combat % : activez un jury pour départager',m.n;
      end if;
    end if;
    update public.matches set winner=v_winner,decided_by=v_decided_by where id=m.id;
    v_winners:=array_append(v_winners,v_winner);
  end loop;
  insert into public.points(tournament_id,code_id,total,updated_at)
  select t.id,e.code_id,count(*)::integer,now() from unnest(v_winners) as picked(entry_id)
  join public.entries e on e.id=picked.entry_id group by e.code_id
  on conflict(tournament_id,code_id) do update set total=public.points.total+excluded.total,updated_at=now();
  select count(distinct e.code_id) into v_winner_count from public.matches mm join public.entries e on e.id=mm.winner
  where mm.tournament_id=t.id and mm.round=v_round and mm.winner is not null;
  if v_winner_count=1 or exists (select 1 from public.matches fm where fm.tournament_id=t.id and fm.round=v_round and fm.phase='grand_final' and fm.winner is not null) then update public.tournaments set status='done' where id=t.id; v_finished:=true; end if;
  return jsonb_build_object('round',v_round,'matches',v_open,'finished',v_finished,'winners',v_winner_count);
end
$function$;


CREATE OR REPLACE FUNCTION public.app_admin_round_info(p_admin_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  r integer;
  totalp integer;
  ready integer;
  complete integer;
  jurors integer;
  opens integer;
  votes_n integer;
  jury_n integer;
  jury_req integer;
  closing timestamptz;
begin
  if not exists (
    select 1 from public.codes
    where id = p_admin_id and active and role = 'admin'
  ) then
    raise exception 'Admin requis';
  end if;

  select * into t
  from public.tournaments
  where status in ('upload', 'live', 'done')
  order by created_at desc
  limit 1;

  select count(*) into totalp
  from public.codes
  where role = 'participant' and active;

  if t.id is not null then
    select count(distinct code_id) into ready
    from public.entries
    where tournament_id = t.id and position = 1;

    select count(*) into complete
    from (
      select code_id
      from public.entries
      where tournament_id = t.id
      group by code_id
      having count(distinct position) = 3
    ) participants_with_three;

    select coalesce(max(round), 0) into r
    from public.matches
    where tournament_id = t.id;

    select count(*) into opens
    from public.matches
    where tournament_id = t.id and round = r and winner is null;

    select count(*) into votes_n
    from public.votes v
    join public.matches m on m.id = v.match_id
    where m.tournament_id = t.id and m.round = r;

    select count(*) into jurors
    from public.codes
    where role = 'jury' and active;

    select count(*) into jury_n
    from public.votes v
    join public.codes c on c.id = v.code_id
    join public.matches m on m.id = v.match_id
    where m.tournament_id = t.id
      and m.round = r
      and m.winner is null
      and c.role = 'jury'
      and c.active;

    jury_req := case
      when t.jury_enabled then jurors * opens
      else 0
    end;

    select max(closes_at) into closing
    from public.matches
    where tournament_id = t.id and round = r and winner is null;
  else
    ready := 0;
    complete := 0;
    jurors := 0;
    jury_n := 0;
    jury_req := 0;
    opens := 0;
    votes_n := 0;
    closing := null;
    r := 0;
  end if;

  return jsonb_build_object(
    'tournament', case
      when t.id is null then null
      else jsonb_build_object('name', t.name, 'jury_enabled', t.jury_enabled, 'status', t.status)
    end,
    'finished', coalesce(t.status = 'done', false),
    'round', nullif(r, 0),
    'next_round', r + 1,
    'next_opening', case
      when r > 0
        and (select count(*) from public.matches where tournament_id = t.id and round = r) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and winner is not null) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and phase = 'knockout') = 2
      then 4 else (r % 3) + 1 end,
    'matches', (select count(*) from public.matches where tournament_id = t.id and round = r),
    'open', opens,
    'votes', votes_n,
    'jury_votes', jury_n,
    'jury_required', jury_req,
    'closes_at', closing,
    'participants', totalp,
    'ready_participants', ready,
    'complete_participants', complete,
    'jurors', jurors,
    'openings', jsonb_build_object(
      '1', (select count(*) from public.entries where tournament_id = t.id and position = 1),
      '2', (select count(*) from public.entries where tournament_id = t.id and position = 2),
      '3', (select count(*) from public.entries where tournament_id = t.id and position = 3),
      '4', (select count(*) from public.entries where tournament_id = t.id and position = 4)
    )
  );
end
$function$;


CREATE OR REPLACE FUNCTION public.app_my_entries(p_code_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare t public.tournaments%rowtype; r jsonb; can_submit_final boolean := false;
begin
 if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then raise exception 'Participant requis'; end if;
 select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
 if t.id is not null and t.status='live' then select coalesce(
      count(*) = 2
      and count(*) filter (where m.winner is not null) = 2
      and count(*) filter (where m.phase = 'knockout') = 2
      and bool_or(a.code_id = p_code_id or b.code_id = p_code_id),
      false
    )
    into can_submit_final
    from public.matches m
    join public.entries a on a.id = m.entry_a
    join public.entries b on b.id = m.entry_b
    where m.tournament_id = t.id
      and m.round = (select max(round) from public.matches where tournament_id=t.id); end if;
 select jsonb_build_object(
  'tournament',case when t.id is null then null else jsonb_build_object('id',t.id,'name',t.name,'status',t.status) end,
  'can_submit_final',can_submit_final,
  'entries',coalesce((select jsonb_agg(jsonb_build_object('id',id,'position',position,'title',title,'audio_key',audio_key,'duration_sec',duration_sec,'size_bytes',size_bytes) order by position) from public.entries where tournament_id=t.id and code_id=p_code_id),'[]'::jsonb)
 ) into r;
 return r;
end
$function$;

CREATE OR REPLACE FUNCTION public.app_prepare_upload(p_code_id uuid, p_ext text)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare t public.tournaments%rowtype; path text; can_submit_final boolean := false;
begin
 if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then raise exception 'Participant requis'; end if;
 select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
 if t.id is not null and t.status='live' then select coalesce(
      count(*) = 2
      and count(*) filter (where m.winner is not null) = 2
      and count(*) filter (where m.phase = 'knockout') = 2
      and bool_or(a.code_id = p_code_id or b.code_id = p_code_id),
      false
    )
    into can_submit_final
    from public.matches m
    join public.entries a on a.id = m.entry_a
    join public.entries b on b.id = m.entry_b
    where m.tournament_id = t.id
      and m.round = (select max(round) from public.matches where tournament_id=t.id); end if;
 if t.id is null or p_ext is null or p_ext not in ('mp3','aac','ogg','m4a')
   or not (t.status='upload' or (t.status='live' and can_submit_final)) then
   raise exception 'Envoi fermé ou format audio invalide';
 end if;
 path := p_code_id::text || '/' || gen_random_uuid()::text || '.' || p_ext;
 return path;
end
$function$;

CREATE OR REPLACE FUNCTION public.app_save_entry(p_code_id uuid, p_position integer, p_title text, p_path text, p_duration integer)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare t public.tournaments%rowtype; sz bigint; can_submit_final boolean := false;
begin
 if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then raise exception 'Participant requis'; end if;
 select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
 if t.id is not null and t.status='live' then select coalesce(
      count(*) = 2
      and count(*) filter (where m.winner is not null) = 2
      and count(*) filter (where m.phase = 'knockout') = 2
      and bool_or(a.code_id = p_code_id or b.code_id = p_code_id),
      false
    )
    into can_submit_final
    from public.matches m
    join public.entries a on a.id = m.entry_a
    join public.entries b on b.id = m.entry_b
    where m.tournament_id = t.id
      and m.round = (select max(round) from public.matches where tournament_id=t.id); end if;
 if t.id is null or p_position not between 1 and 4
   or (p_position between 1 and 3 and t.status <> 'upload')
   or (p_position=4 and not (t.status='live' and can_submit_final))
   or length(trim(p_title))<2 or length(p_title)>80 or p_duration<1 or p_duration>150
   or split_part(p_path,'/',1)<>p_code_id::text
   or split_part(p_path,'.',array_length(string_to_array(p_path,'.'),1)) not in ('mp3','aac','ogg','m4a') then
   raise exception 'Données invalides ou dépôt de l’opening final non autorisé';
 end if;
 select (metadata->>'size')::bigint into sz from storage.objects where bucket_id='openings' and name=p_path;
 if sz is null or sz>3500000 then raise exception 'Fichier absent ou trop volumineux'; end if;
 insert into public.entries(tournament_id,code_id,position,title,audio_key,duration_sec,size_bytes)
 values(t.id,p_code_id,p_position,trim(p_title),p_path,p_duration,sz)
 on conflict(tournament_id,code_id,position) do update set title=excluded.title,audio_key=excluded.audio_key,duration_sec=excluded.duration_sec,size_bytes=excluded.size_bytes;
 insert into public.upload_slots(tournament_id,code_id,position,status)
 values(t.id,p_code_id,p_position,'uploaded')
 on conflict(tournament_id,code_id,position) do update set status='uploaded';
end
$function$;

CREATE OR REPLACE FUNCTION public.app_bracket(p_code_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.codes%rowtype;
  t public.tournaments%rowtype;
  result jsonb;
begin
  select * into c
  from public.codes
  where id = p_code_id and active = true;

  if not found then
    raise exception 'Session invalide';
  end if;

  select * into t
  from public.tournaments
  where status in ('upload', 'live', 'done')
  order by created_at desc
  limit 1;

  if not found then
    return jsonb_build_object(
      'tournament', null,
      'champion', null,
      'finalist', null,
      'rounds', '[]'::jsonb
    );
  end if;

  select jsonb_build_object(
    'tournament', jsonb_build_object(
      'name', t.name,
      'status', t.status,
      'jury_enabled', t.jury_enabled
    ),
    'champion', case
      when t.status = 'done' then (
        select jsonb_build_object('pseudo', winner_code.pseudo, 'title', winner_entry.title)
        from public.matches final_match
        join public.entries winner_entry on winner_entry.id = final_match.winner
        join public.codes winner_code on winner_code.id = winner_entry.code_id
        where final_match.tournament_id = t.id
          and final_match.winner is not null
        order by (final_match.phase = 'grand_final') desc, final_match.round desc, final_match.n asc
        limit 1
      )
      else null
    end,
    'finalist', case
      when t.status = 'done' then (
        select jsonb_build_object('pseudo', loser_code.pseudo, 'title', loser_entry.title)
        from public.matches final_match
        join public.entries loser_entry
          on loser_entry.id = case
            when final_match.winner = final_match.entry_a then final_match.entry_b
            else final_match.entry_a
          end
        join public.codes loser_code on loser_code.id = loser_entry.code_id
        where final_match.tournament_id = t.id
          and final_match.winner is not null
        order by (final_match.phase = 'grand_final') desc, final_match.round desc, final_match.n asc
        limit 1
      )
      else null
    end,
    'rounds', coalesce((
      select jsonb_agg(
        jsonb_build_object('round', grouped.round, 'matches', grouped.matches)
        order by grouped.round
      )
      from (
        select m.round,
          jsonb_agg(
            jsonb_build_object(
              'id', m.id,
              'n', m.n,
              'state', case
                when m.winner is not null then 'closed'
                when m.closes_at > now() then 'open'
                else 'closing'
              end,
              'decided_by', m.decided_by,
              'phase', m.phase,
              'slot_1', jsonb_build_object(
                'entry_id', a.id,
                'mine', a.code_id = p_code_id,
                'votes', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v where v.match_id = m.id and v.entry_id = a.id)
                  else null end,
                'pub', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and v.entry_id = a.id and vc.role <> 'jury')
                  else null end,
                'jury', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and v.entry_id = a.id and vc.role = 'jury')
                  else null end,
                'score', case when t.jury_enabled and (m.winner is not null or t.status = 'done') then
                  round((
                    coalesce(
                      (select count(*) * 100.0 / nullif((select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and vc.role <> 'jury'), 0)
                       from public.votes v join public.codes vc on vc.id = v.code_id
                       where v.match_id = m.id and v.entry_id = a.id and vc.role <> 'jury'), 0
                    ) +
                    coalesce(
                      (select count(*) * 100.0 / nullif((select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and vc.role = 'jury'), 0)
                       from public.votes v join public.codes vc on vc.id = v.code_id
                       where v.match_id = m.id and v.entry_id = a.id and vc.role = 'jury'), 0
                    )
                  ) / 2)::integer
                  else null end,
                'won', case when m.winner is null then null else m.winner = a.id end,
                'picked', exists(select 1 from public.votes v where v.match_id = m.id and v.code_id = p_code_id and v.entry_id = a.id),
                'pseudo', case when t.status = 'done' or (m.winner is not null and a.id <> m.winner) then ca.pseudo else null end,
                'title', case when t.status = 'done' or (m.winner is not null and a.id <> m.winner) then a.title else null end
              ),
              'slot_2', jsonb_build_object(
                'entry_id', b.id,
                'mine', b.code_id = p_code_id,
                'votes', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v where v.match_id = m.id and v.entry_id = b.id)
                  else null end,
                'pub', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and v.entry_id = b.id and vc.role <> 'jury')
                  else null end,
                'jury', case when m.winner is not null or t.status = 'done' then
                  (select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and v.entry_id = b.id and vc.role = 'jury')
                  else null end,
                'score', case when t.jury_enabled and (m.winner is not null or t.status = 'done') then
                  round((
                    coalesce(
                      (select count(*) * 100.0 / nullif((select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and vc.role <> 'jury'), 0)
                       from public.votes v join public.codes vc on vc.id = v.code_id
                       where v.match_id = m.id and v.entry_id = b.id and vc.role <> 'jury'), 0
                    ) +
                    coalesce(
                      (select count(*) * 100.0 / nullif((select count(*) from public.votes v join public.codes vc on vc.id = v.code_id where v.match_id = m.id and vc.role = 'jury'), 0)
                       from public.votes v join public.codes vc on vc.id = v.code_id
                       where v.match_id = m.id and v.entry_id = b.id and vc.role = 'jury'), 0
                    )
                  ) / 2)::integer
                  else null end,
                'won', case when m.winner is null then null else m.winner = b.id end,
                'picked', exists(select 1 from public.votes v where v.match_id = m.id and v.code_id = p_code_id and v.entry_id = b.id),
                'pseudo', case when t.status = 'done' or (m.winner is not null and b.id <> m.winner) then cb.pseudo else null end,
                'title', case when t.status = 'done' or (m.winner is not null and b.id <> m.winner) then b.title else null end
              ),
              'vote_details', case when m.winner is not null or t.status = 'done' then coalesce((
                select jsonb_agg(jsonb_build_object('pseudo', vc.pseudo, 'role', vc.role, 'entry_id', v.entry_id) order by v.created_at)
                from public.votes v join public.codes vc on vc.id = v.code_id
                where v.match_id = m.id
              ), '[]'::jsonb) else '[]'::jsonb end,
              'tiebreak_details', case when m.winner is not null or t.status = 'done' then coalesce((
                select jsonb_agg(jsonb_build_object('pseudo', jc.pseudo, 'role', 'jury', 'entry_id', j.entry_id) order by j.created_at)
                from public.jury_tiebreak_votes j join public.codes jc on jc.id = j.code_id
                where j.match_id = m.id
              ), '[]'::jsonb) else '[]'::jsonb end
            )
            order by m.n
          ) as matches
        from public.matches m
        join public.entries a on a.id = m.entry_a
        join public.codes ca on ca.id = a.code_id
        join public.entries b on b.id = m.entry_b
        join public.codes cb on cb.id = b.code_id
        where m.tournament_id = t.id
        group by m.round
      ) grouped
    ), '[]'::jsonb)
  ) into result;

  return result;
end
$function$;


CREATE OR REPLACE FUNCTION public.app_duel(p_code_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.codes%rowtype; t public.tournaments%rowtype; result jsonb;
begin
 select * into c from public.codes where id=p_code_id and active=true;
 if not found then raise exception 'Session invalide'; end if;
 select * into t from public.tournaments where status='live' order by created_at desc limit 1;
 if not found then return jsonb_build_object('tournament',null,'role',c.role,'matches','[]'::jsonb); end if;
 select jsonb_build_object(
  'tournament',jsonb_build_object('name',t.name),
  'role',c.role,
  'matches',coalesce(jsonb_agg(jsonb_build_object(
   'id',m.id,'round',m.round,'n',m.n,'phase',m.phase,'closes_at',m.closes_at,
   'open',(m.winner is null and m.closes_at > now()),
   'slot_1',jsonb_build_object('entry_id',a.id,'audio_key',a.audio_key,'duration_sec',a.duration_sec,'mine',(a.code_id=c.id),'liked',exists(select 1 from public.likes l where l.entry_id=a.id and l.code_id=c.id),'likes',(select count(*) from public.likes l where l.entry_id=a.id)),
   'slot_2',jsonb_build_object('entry_id',b.id,'audio_key',b.audio_key,'duration_sec',b.duration_sec,'mine',(b.code_id=c.id),'liked',exists(select 1 from public.likes l where l.entry_id=b.id and l.code_id=c.id),'likes',(select count(*) from public.likes l where l.entry_id=b.id)),
   'my_vote',(select v.entry_id from public.votes v where v.match_id=m.id and v.code_id=c.id),
   'can_jury_vote',(c.role='jury' and t.jury_enabled and m.winner is null and m.closes_at <= now()
      and not exists(select 1 from public.votes v where v.match_id=m.id and v.code_id=c.id)
      and (select count(*) from public.votes v join public.codes cc on cc.id=v.code_id where v.match_id=m.id and cc.role='jury' and cc.active)
          < (select count(*) from public.codes cc where cc.role='jury' and cc.active)),
   'can_jury_tiebreak',(c.role='jury' and t.jury_enabled and m.winner is null and m.closes_at <= now()
      and exists(select 1 from public.votes v where v.match_id=m.id and v.code_id=c.id)
      and not exists(select 1 from public.jury_tiebreak_votes jt where jt.match_id=m.id and jt.code_id=c.id)
      and (
        select
          coalesce(
            count(*) filter(where vc.active and vc.role <> 'jury' and v.entry_id=m.entry_a)::numeric
            / nullif(count(*) filter(where vc.active and vc.role <> 'jury'),0), 0
          )
          + coalesce(
            count(*) filter(where vc.active and vc.role='jury' and v.entry_id=m.entry_a)::numeric
            / nullif(count(*) filter(where vc.active and vc.role='jury'),0), 0
          )
          =
          coalesce(
            count(*) filter(where vc.active and vc.role <> 'jury' and v.entry_id=m.entry_b)::numeric
            / nullif(count(*) filter(where vc.active and vc.role <> 'jury'),0), 0
          )
          + coalesce(
            count(*) filter(where vc.active and vc.role='jury' and v.entry_id=m.entry_b)::numeric
            / nullif(count(*) filter(where vc.active and vc.role='jury'),0), 0
          )
        from public.votes v
        join public.codes vc on vc.id=v.code_id
        where v.match_id=m.id
      )),
   'my_tiebreak',(select j.entry_id from public.jury_tiebreak_votes j where j.match_id=m.id and j.code_id=c.id)
  ) order by m.round,m.n),'[]'::jsonb)
 ) into result
 from public.matches m join public.entries a on a.id=m.entry_a join public.entries b on b.id=m.entry_b
 where m.tournament_id=t.id and m.winner is null;
 return result;
end;
$function$;
