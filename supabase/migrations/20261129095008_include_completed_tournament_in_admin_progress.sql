CREATE OR REPLACE FUNCTION public.app_admin_opening_progress(p_admin_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  t public.tournaments%rowtype;
  r integer;
  result jsonb;
  jurytotal integer;
  juryvoted integer;
  matches_total integer;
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

  select coalesce(max(round), 0) into r
  from public.matches
  where tournament_id = t.id;

  select count(*) into matches_total
  from public.matches
  where tournament_id = t.id and round = r and winner is null;

  select count(*) into jurytotal
  from public.codes
  where role = 'jury' and active;

  select count(*) into juryvoted
  from public.codes c
  where c.role = 'jury'
    and c.active
    and matches_total > 0
    and (
      select count(distinct v.match_id)
      from public.votes v
      join public.matches m on m.id = v.match_id
      where v.code_id = c.id
        and m.tournament_id = t.id
        and m.round = r
        and m.winner is null
    ) = matches_total;

  select jsonb_build_object(
    'tournament', t.name,
    'jury_total', jurytotal,
    'jury_voted', juryvoted,
    'jury_round', nullif(r, 0),
    'participants', coalesce((
      select jsonb_agg(jsonb_build_object(
        'pseudo', c.pseudo,
        'openings_count', x.cnt,
        'opening_1', x.o1,
        'opening_2', x.o2,
        'opening_3', x.o3
      ) order by c.pseudo)
      from public.codes c
      left join lateral (
        select count(*) cnt,
          bool_or(position = 1) o1,
          bool_or(position = 2) o2,
          bool_or(position = 3) o3
        from public.entries e
        where e.code_id = c.id and e.tournament_id = t.id
      ) x on true
      where c.role = 'participant' and c.active
    ), '[]'::jsonb),
    'jury_members', coalesce((
      select jsonb_agg(jsonb_build_object(
        'pseudo', c.pseudo,
        'has_voted', (
          matches_total > 0
          and (
            select count(distinct v.match_id)
            from public.votes v
            join public.matches m on m.id = v.match_id
            where v.code_id = c.id
              and m.tournament_id = t.id
              and m.round = r
              and m.winner is null
          ) = matches_total
        )
      ))
      from public.codes c
      where c.role = 'jury' and c.active
    ), '[]'::jsonb)
  ) into result;

  return result;
end
$function$
;