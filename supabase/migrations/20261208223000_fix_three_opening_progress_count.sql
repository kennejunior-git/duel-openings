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
      having count(distinct position) filter (where position between 1 and 3) = 3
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