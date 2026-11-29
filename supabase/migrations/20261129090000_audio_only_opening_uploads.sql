-- Enforce audio-only uploads for participant openings. MP4/M4V and video MIME types are excluded.
create or replace function public.app_prepare_upload(p_code_id uuid, p_ext text)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  t public.tournaments%rowtype;
  path text;
begin
  if not exists (
    select 1 from public.codes
    where id = p_code_id and active and role = 'participant'
  ) then
    raise exception 'Participant requis';
  end if;

  select * into t
  from public.tournaments
  where status = 'upload'
  order by created_at desc
  limit 1;

  if t.id is null or p_ext is null or p_ext not in ('mp3', 'aac', 'ogg') then
    raise exception 'Envoi fermé ou format audio invalide';
  end if;

  path := p_code_id::text || '/' || gen_random_uuid()::text || '.' || p_ext;
  return path;
end
$function$;

update storage.buckets
set allowed_mime_types = array['audio/mpeg', 'audio/aac', 'audio/ogg']::text[]
where id = 'openings';
