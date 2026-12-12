CREATE OR REPLACE FUNCTION public.app_duel_vote_counts(p_code_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.codes%rowtype;
  t public.tournaments%rowtype;
  v_round integer;
begin
  select * into c from public.codes where id = p_code_id and active = true;
  if not found then raise exception 'Session invalide'; end if;

  select * into t from public.tournaments
  where status = 'live'
  order by created_at desc
  limit 1;

  if not found then
    return jsonb_build_object('round', null, 'matches', '[]'::jsonb);
  end if;

  select coalesce(max(round), 0) into v_round
  from public.matches where tournament_id = t.id;

  return jsonb_build_object(
    'round', v_round,
    'matches', coalesce((
      select jsonb_agg(jsonb_build_object(
        'match_id', m.id,
        'n', m.n,
        'opening_a', (
          select count(*) from public.votes v
          join public.codes voter on voter.id = v.code_id
          where v.match_id = m.id and v.entry_id = m.entry_a
            and voter.active and voter.role in ('participant', 'votant')
        ),
        'opening_b', (
          select count(*) from public.votes v
          join public.codes voter on voter.id = v.code_id
          where v.match_id = m.id and v.entry_id = m.entry_b
            and voter.active and voter.role in ('participant', 'votant')
        )
      ) order by m.n)
      from public.matches m
      where m.tournament_id = t.id and m.round = v_round
    ), '[]'::jsonb)
  );
end;
$function$;
