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
    'next_opening', least(r + 1, 3),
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
      '3', (select count(*) from public.entries where tournament_id = t.id and position = 3)
    )
  );
end
$function$
;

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

    insert into public.matches(tournament_id, round, n, entry_a, entry_b, closes_at, phase)
    select
      t.id,
      1,
      ((a.rn + 1) / 2)::integer,
      a.entry_id,
      b.entry_id,
      now() + make_interval(mins => p_minutes),
      'knockout'
    from (
      select e.id as entry_id,
        row_number() over (order by random()) as rn
      from public.codes c
      join public.entries e on e.code_id = c.id
      where c.role = 'participant'
        and c.active
        and e.tournament_id = t.id
        and e.position = 1
    ) a
    join (
      select e.id as entry_id,
        row_number() over (order by random()) as rn
      from public.codes c
      join public.entries e on e.code_id = c.id
      where c.role = 'participant'
        and c.active
        and e.tournament_id = t.id
        and e.position = 1
    ) b on b.rn = a.rn + 1
    where mod(a.rn, 2) = 1;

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

    v_opening := least(v_next_round, 3);

    if t.jury_enabled then
      select count(*) into v_jurors
      from public.codes
      where role = 'jury' and active;

      if v_jurors < 1 or mod(v_jurors, 2) = 0 then
        raise exception 'Le jury activé doit compter un nombre impair de jurés actifs';
      end if;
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
$function$
;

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
  if not exists (
    select 1 from public.codes
    where id = p_admin_id and active and role = 'admin'
  ) then
    raise exception 'Admin requis';
  end if;

  select * into t
  from public.tournaments
  where status = 'live'
  order by created_at desc
  limit 1
  for update;

  if not found then
    raise exception 'Aucun tournoi en cours';
  end if;

  select coalesce(max(round), 0) into v_round
  from public.matches
  where tournament_id = t.id;

  select count(*) into v_matches
  from public.matches
  where tournament_id = t.id and round = v_round;

  select count(*) into v_open
  from public.matches
  where tournament_id = t.id and round = v_round and winner is null;

  if v_matches = 0 or v_open = 0 then
    raise exception 'Aucun combat à clôturer';
  end if;

  if exists (
    select 1 from public.matches
    where tournament_id = t.id
      and round = v_round
      and winner is null
      and closes_at > now()
  ) then
    raise exception 'Le temps de vote n’est pas encore terminé';
  end if;

  if t.jury_enabled then
    select count(*) into v_jurors
    from public.codes
    where role = 'jury' and active;

    if v_jurors < 1 or mod(v_jurors, 2) = 0 then
      raise exception 'Le jury activé doit compter un nombre impair de jurés actifs';
    end if;

    select count(*) into v_jury_votes
    from public.votes v
    join public.matches mm on mm.id = v.match_id
    join public.codes cc on cc.id = v.code_id
    where mm.tournament_id = t.id
      and mm.round = v_round
      and mm.winner is null
      and cc.role = 'jury'
      and cc.active;

    v_jury_required := v_jurors * v_open;
    if v_jury_votes < v_jury_required then
      raise exception 'Votes du jury incomplets : % sur %', v_jury_votes, v_jury_required;
    end if;
  end if;

  for m in
    select *
    from public.matches
    where tournament_id = t.id
      and round = v_round
      and winner is null
    order by n
    for update
  loop
    select
      count(*) filter (where cc.active and cc.role <> 'jury' and v.entry_id = m.entry_a),
      count(*) filter (where cc.active and cc.role <> 'jury' and v.entry_id = m.entry_b),
      count(*) filter (where cc.active and cc.role = 'jury' and v.entry_id = m.entry_a),
      count(*) filter (where cc.active and cc.role = 'jury' and v.entry_id = m.entry_b)
    into v_pub_a, v_pub_b, v_jury_a, v_jury_b
    from public.votes v
    join public.codes cc on cc.id = v.code_id
    where v.match_id = m.id;

    v_pub_total := v_pub_a + v_pub_b;
    v_jury_total := v_jury_a + v_jury_b;

    if t.jury_enabled then
      v_score_a :=
        coalesce(v_pub_a::numeric / nullif(v_pub_total, 0), 0)
        + coalesce(v_jury_a::numeric / nullif(v_jury_total, 0), 0);
      v_score_b :=
        coalesce(v_pub_b::numeric / nullif(v_pub_total, 0), 0)
        + coalesce(v_jury_b::numeric / nullif(v_jury_total, 0), 0);

      if v_score_a > v_score_b then
        v_winner := m.entry_a;
        v_decided_by := 'pondere';
      elsif v_score_b > v_score_a then
        v_winner := m.entry_b;
        v_decided_by := 'pondere';
      else
        select
          count(*) filter (where j.entry_id = m.entry_a),
          count(*) filter (where j.entry_id = m.entry_b),
          count(*)
        into v_tie_a, v_tie_b, v_tie_total
        from public.jury_tiebreak_votes j
        join public.codes jc on jc.id = j.code_id
        where j.match_id = m.id
          and jc.role = 'jury'
          and jc.active;

        if v_tie_total < v_jurors then
          raise exception 'Départage du jury incomplet pour le combat % : % sur %', m.n, v_tie_total, v_jurors;
        elsif v_tie_a > v_tie_b then
          v_winner := m.entry_a;
          v_decided_by := 'jury';
        elsif v_tie_b > v_tie_a then
          v_winner := m.entry_b;
          v_decided_by := 'jury';
        elsif random() < 0.5 then
          v_winner := m.entry_a;
          v_decided_by := 'tirage';
        else
          v_winner := m.entry_b;
          v_decided_by := 'tirage';
        end if;
      end if;
    else
      if v_pub_a > v_pub_b then
        v_winner := m.entry_a;
        v_decided_by := 'votes';
      elsif v_pub_b > v_pub_a then
        v_winner := m.entry_b;
        v_decided_by := 'votes';
      elsif random() < 0.5 then
        v_winner := m.entry_a;
        v_decided_by := 'tirage';
      else
        v_winner := m.entry_b;
        v_decided_by := 'tirage';
      end if;
    end if;

    update public.matches
    set winner = v_winner, decided_by = v_decided_by
    where id = m.id;

    v_winners := array_append(v_winners, v_winner);
  end loop;

  insert into public.points(tournament_id, code_id, total, updated_at)
  select t.id, e.code_id, count(*)::integer, now()
  from unnest(v_winners) as picked(entry_id)
  join public.entries e on e.id = picked.entry_id
  group by e.code_id
  on conflict (tournament_id, code_id)
  do update set total = public.points.total + excluded.total, updated_at = now();

  select count(distinct e.code_id) into v_winner_count
  from public.matches mm
  join public.entries e on e.id = mm.winner
  where mm.tournament_id = t.id and mm.round = v_round and mm.winner is not null;

  if v_winner_count = 1 then
    update public.tournaments set status = 'done' where id = t.id;
    v_finished := true;
  end if;

  return jsonb_build_object(
    'round', v_round,
    'matches', v_open,
    'finished', v_finished,
    'winners', v_winner_count
  );
end
$function$
;

CREATE OR REPLACE FUNCTION public.app_admin_reset_rounds(p_admin_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  removed integer;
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
  limit 1
  for update;

  if not found then
    raise exception 'Aucun tournoi à réinitialiser';
  end if;

  delete from public.matches
  where tournament_id = t.id;

  get diagnostics removed = row_count;

  delete from public.points
  where tournament_id = t.id;

  update public.tournaments
  set status = 'upload'
  where id = t.id;

  return jsonb_build_object('removed_matches', removed, 'tournament', t.name);
end
$function$
;