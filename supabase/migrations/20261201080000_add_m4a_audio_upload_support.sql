create or replace function public.app_prepare_upload(p_code_id uuid, p_ext text)
returns text language plpgsql security definer set search_path = ''
as $function$
declare t public.tournaments%rowtype; path text;
begin
  if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then raise exception 'Participant requis'; end if;
  select * into t from public.tournaments where status='upload' order by created_at desc limit 1;
  if t.id is null or p_ext is null or p_ext not in ('mp3','aac','ogg','m4a') then raise exception 'Envoi fermé ou format audio invalide'; end if;
  path := p_code_id::text || '/' || gen_random_uuid()::text || '.' || p_ext;
  return path;
end
$function$;

create or replace function public.app_save_entry(p_code_id uuid, p_position integer, p_title text, p_path text, p_duration integer)
returns void language plpgsql security definer set search_path = ''
as $function$
declare t public.tournaments%rowtype; sz bigint;
begin
 if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then raise exception 'Participant requis'; end if;
 select * into t from public.tournaments where status='upload' order by created_at desc limit 1;
 if t.id is null or p_position not between 1 and 3 or length(trim(p_title))<2 or length(p_title)>80 or p_duration<1 or p_duration>150 or split_part(p_path,'/',1)<>p_code_id::text or split_part(p_path,'.',array_length(string_to_array(p_path,'.'),1)) not in ('mp3','aac','ogg','m4a') then raise exception 'Données invalides'; end if;
 select (metadata->>'size')::bigint into sz from storage.objects where bucket_id='openings' and name=p_path;
 if sz is null or sz>3500000 then raise exception 'Fichier absent ou trop volumineux'; end if;
 insert into public.entries(tournament_id,code_id,position,title,audio_key,duration_sec,size_bytes) values(t.id,p_code_id,p_position,trim(p_title),p_path,p_duration,sz)
 on conflict(tournament_id,code_id,position) do update set title=excluded.title,audio_key=excluded.audio_key,duration_sec=excluded.duration_sec,size_bytes=excluded.size_bytes;
 insert into public.upload_slots(tournament_id,code_id,position,status) values(t.id,p_code_id,p_position,'uploaded')
 on conflict(tournament_id,code_id,position) do update set status='uploaded';
end
$function$;

create or replace function public.app_admin_prepare_upload(p_admin_id uuid, p_participant_id uuid, p_ext text)
returns text language plpgsql security definer set search_path = ''
as $function$
declare t public.tournaments%rowtype; path text;
begin
 if not exists(select 1 from public.codes where id=p_admin_id and active=true and role='admin') then raise exception 'Admin requis'; end if;
 if not exists(select 1 from public.codes where id=p_participant_id and active=true and role='participant') then raise exception 'Participant invalide'; end if;
 select * into t from public.tournaments where status='upload' order by created_at desc limit 1;
 if t.id is null or p_ext not in ('mp3','aac','ogg','m4a') then raise exception 'Envoi fermé ou format invalide'; end if;
 path := p_participant_id::text || '/' || gen_random_uuid()::text || '.' || p_ext; return path;
end
$function$;

create or replace function public.app_admin_save_entry(p_admin_id uuid, p_participant_id uuid, p_position integer, p_title text, p_path text, p_duration integer)
returns void language plpgsql security definer set search_path = ''
as $function$
declare t public.tournaments%rowtype; sz bigint;
begin
 if not exists(select 1 from public.codes where id=p_admin_id and active=true and role='admin') then raise exception 'Admin requis'; end if;
 if not exists(select 1 from public.codes where id=p_participant_id and active=true and role='participant') then raise exception 'Participant invalide'; end if;
 select * into t from public.tournaments where status='upload' order by created_at desc limit 1;
 if t.id is null or p_position not between 1 and 3 or length(trim(p_title))<2 or length(p_title)>80 or p_duration<1 or p_duration>150 or split_part(p_path,'/',1)<>p_participant_id::text or split_part(p_path,'.',array_length(string_to_array(p_path,'.'),1)) not in ('mp3','aac','ogg','m4a') then raise exception 'Données invalides ou envoi fermé'; end if;
 select (metadata->>'size')::bigint into sz from storage.objects where bucket_id='openings' and name=p_path;
 if sz is null or sz>3500000 then raise exception 'Fichier absent ou trop volumineux'; end if;
 insert into public.entries(tournament_id,code_id,position,title,audio_key,duration_sec,size_bytes) values(t.id,p_participant_id,p_position,trim(p_title),p_path,p_duration,sz)
 on conflict(tournament_id,code_id,position) do update set title=excluded.title,audio_key=excluded.audio_key,duration_sec=excluded.duration_sec,size_bytes=excluded.size_bytes;
 insert into public.upload_slots(tournament_id,code_id,position,status) values(t.id,p_participant_id,p_position,'uploaded')
 on conflict(tournament_id,code_id,position) do update set status='uploaded';
end
$function$;

update storage.buckets set allowed_mime_types=array['audio/mpeg','audio/aac','audio/ogg','audio/mp4','audio/x-m4a'] where id='openings';
