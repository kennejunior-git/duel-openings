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
   'id',m.id,'round',m.round,'n',m.n,'closes_at',m.closes_at,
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
$function$
;