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