CREATE OR REPLACE FUNCTION public.app_admin_opening_library(p_admin_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE t public.tournaments%rowtype; result jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.codes WHERE id=p_admin_id AND active=true AND role='admin') THEN
    RAISE EXCEPTION 'Admin requis';
  END IF;
  SELECT * INTO t FROM public.tournaments WHERE status IN ('upload','live','done') ORDER BY created_at DESC LIMIT 1;
  SELECT jsonb_build_object(
    'tournament', t.name,
    'entries', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id',e.id,'pseudo',COALESCE(c.pseudo,'Participant sans pseudo'),
        'position',e.position,'title',e.title,'audio_key',e.audio_key,
        'duration_sec',e.duration_sec,'size_bytes',e.size_bytes,'created_at',e.created_at
      ) ORDER BY e.position,c.pseudo)
      FROM public.entries e JOIN public.codes c ON c.id=e.code_id
      WHERE e.tournament_id=t.id AND c.role='participant'
    ),'[]'::jsonb)
  ) INTO result;
  RETURN result;
END
$function$;
REVOKE ALL ON FUNCTION public.app_admin_opening_library(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.app_admin_opening_library(uuid) TO anon, authenticated;
