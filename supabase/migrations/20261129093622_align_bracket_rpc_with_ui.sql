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
        order by final_match.round desc, final_match.n desc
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
        order by final_match.round desc, final_match.n desc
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
$function$
;