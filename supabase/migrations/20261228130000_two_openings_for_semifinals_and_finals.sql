alter table public.entries drop constraint if exists entries_position_check;
alter table public.entries add constraint entries_position_check check ("position" between 1 and 5);
alter table public.upload_slots drop constraint if exists upload_slots_position_check;
alter table public.upload_slots add constraint upload_slots_position_check check ("position" between 1 and 5);

create or replace function public.app_my_entries(p_code_id uuid)
returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare
  t public.tournaments%rowtype;
  r jsonb;
  can_submit_finals boolean := false;
  can_replace_greatmind boolean := false;
begin
  if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then
    raise exception 'Participant requis';
  end if;
  select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
  if t.id is not null and t.status='live' then
    select coalesce(
      count(*)=4
      and count(*) filter(where m.winner is not null)=4
      and count(*) filter(where m.phase='knockout')=4
      and bool_or(w.code_id=p_code_id),
      false
    )
    into can_submit_finals
    from public.matches m
    join public.entries a on a.id=m.entry_a
    join public.entries b on b.id=m.entry_b
    left join public.entries w on w.id=m.winner
    where m.tournament_id=t.id
      and m.round=(select max(round) from public.matches where tournament_id=t.id);
    select exists(select 1 from public.codes c where c.id=p_code_id and c.pseudo='Greatmind')
      and (select max(round) from public.matches where tournament_id=t.id)=2
      and (select count(*) from public.matches where tournament_id=t.id and round=2)=8
      and (select count(*) from public.matches where tournament_id=t.id and round=2 and winner is not null)=8
      and not exists(select 1 from public.matches where tournament_id=t.id and round=3)
    into can_replace_greatmind;
  end if;
  select jsonb_build_object(
    'tournament',case when t.id is null then null else jsonb_build_object('id',t.id,'name',t.name,'status',t.status) end,
    'can_submit_final',can_submit_finals,
    'can_submit_finals',can_submit_finals,
    'can_replace_opening3',can_replace_greatmind,
    'entries',coalesce((
      select jsonb_agg(jsonb_build_object('id',id,'position',position,'title',title,'audio_key',audio_key,'duration_sec',duration_sec,'size_bytes',size_bytes) order by position)
      from public.entries where tournament_id=t.id and code_id=p_code_id
    ),'[]'::jsonb)
  ) into r;
  return r;
end
$function$;

create or replace function public.app_prepare_upload(p_code_id uuid,p_ext text)
returns text language plpgsql security definer set search_path to ''
as $function$
declare
  t public.tournaments%rowtype;
  path text;
  can_submit_finals boolean := false;
  can_replace_greatmind boolean := false;
begin
  if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then
    raise exception 'Participant requis';
  end if;
  select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
  if t.id is not null and t.status='live' then
    select coalesce(
      count(*)=4
      and count(*) filter(where m.winner is not null)=4
      and count(*) filter(where m.phase='knockout')=4
      and bool_or(w.code_id=p_code_id),
      false
    )
    into can_submit_finals
    from public.matches m
    join public.entries a on a.id=m.entry_a
    join public.entries b on b.id=m.entry_b
    left join public.entries w on w.id=m.winner
    where m.tournament_id=t.id
      and m.round=(select max(round) from public.matches where tournament_id=t.id);
    select exists(select 1 from public.codes c where c.id=p_code_id and c.pseudo='Greatmind')
      and (select max(round) from public.matches where tournament_id=t.id)=2
      and (select count(*) from public.matches where tournament_id=t.id and round=2)=8
      and (select count(*) from public.matches where tournament_id=t.id and round=2 and winner is not null)=8
      and not exists(select 1 from public.matches where tournament_id=t.id and round=3)
    into can_replace_greatmind;
  end if;
  if t.id is null or p_ext is null or p_ext not in ('mp3','aac','ogg','m4a')
    or not (t.status='upload' or (t.status='live' and (can_submit_finals or can_replace_greatmind))) then
    raise exception 'Envoi fermé ou format audio invalide';
  end if;
  path := p_code_id::text || '/' || gen_random_uuid()::text || '.' || p_ext;
  return path;
end
$function$;

create or replace function public.app_save_entry(p_code_id uuid,p_position integer,p_title text,p_path text,p_duration integer)
returns void language plpgsql security definer set search_path to ''
as $function$
declare
  t public.tournaments%rowtype;
  sz bigint;
  can_submit_finals boolean := false;
  can_replace_greatmind boolean := false;
begin
  if not exists(select 1 from public.codes where id=p_code_id and active and role='participant') then
    raise exception 'Participant requis';
  end if;
  select * into t from public.tournaments where status in ('upload','live') order by created_at desc limit 1;
  if t.id is not null and t.status='live' then
    select coalesce(
      count(*)=4
      and count(*) filter(where m.winner is not null)=4
      and count(*) filter(where m.phase='knockout')=4
      and bool_or(w.code_id=p_code_id),
      false
    )
    into can_submit_finals
    from public.matches m
    join public.entries a on a.id=m.entry_a
    join public.entries b on b.id=m.entry_b
    left join public.entries w on w.id=m.winner
    where m.tournament_id=t.id
      and m.round=(select max(round) from public.matches where tournament_id=t.id);
    select exists(select 1 from public.codes c where c.id=p_code_id and c.pseudo='Greatmind')
      and (select max(round) from public.matches where tournament_id=t.id)=2
      and (select count(*) from public.matches where tournament_id=t.id and round=2)=8
      and (select count(*) from public.matches where tournament_id=t.id and round=2 and winner is not null)=8
      and not exists(select 1 from public.matches where tournament_id=t.id and round=3)
    into can_replace_greatmind;
  end if;
  if t.id is null
    or p_position not between 1 and 5
    or (p_position between 1 and 3 and not (t.status='upload' or (p_position=3 and can_replace_greatmind)))
    or (p_position in (4,5) and not (t.status='live' and can_submit_finals))
    or length(trim(p_title))<2 or length(p_title)>80
    or p_duration<1 or p_duration>150
    or split_part(p_path,'/',1)<>p_code_id::text
    or split_part(p_path,'.',array_length(string_to_array(p_path,'.'),1)) not in ('mp3','aac','ogg','m4a') then
    raise exception 'Données invalides ou dépôt d’opening non autorisé';
  end if;
  select (metadata->>'size')::bigint into sz
  from storage.objects where bucket_id='openings' and name=p_path;
  if sz is null or sz>3500000 then raise exception 'Fichier absent ou trop volumineux'; end if;
  insert into public.entries(tournament_id,code_id,position,title,audio_key,duration_sec,size_bytes)
  values(t.id,p_code_id,p_position,trim(p_title),p_path,p_duration,sz)
  on conflict(tournament_id,code_id,position) do update
    set title=excluded.title,audio_key=excluded.audio_key,duration_sec=excluded.duration_sec,size_bytes=excluded.size_bytes;
  insert into public.upload_slots(tournament_id,code_id,position,status)
  values(t.id,p_code_id,p_position,'uploaded')
  on conflict(tournament_id,code_id,position) do update set status='uploaded';
end
$function$;

do $migration$
declare
  d text;
  old_text text;
  new_text text;
begin
  select pg_get_functiondef('public.app_admin_start_round(uuid,integer)'::regprocedure) into d;
  old_text := 'v_opening := ((v_next_round - 1) % 3) + 1;';
  if position(old_text in d)=0 then raise exception 'Impossible de localiser le calcul de l’opening du prochain tour'; end if;
  new_text := 'if v_previous_matches = 4 and v_previous_winners = 4 then v_opening := 4; else v_opening := ((v_next_round - 1) % 3) + 1; end if;';
  d := replace(d,old_text,new_text);
  old_text := '    with ranked as (
      select
        m.n,
        m.winner as previous_entry_id,';
  if position(old_text in d)=0 then raise exception 'Impossible de localiser la préparation des demi-finales'; end if;
  new_text := '    if v_next_round = 4 then
      select count(*) into v_final_ready
      from public.matches m
      join public.entries w on w.id=m.winner
      join public.entries semi_entry on semi_entry.tournament_id=t.id and semi_entry.code_id=w.code_id and semi_entry.position=4
      join public.entries final_entry on final_entry.tournament_id=t.id and final_entry.code_id=w.code_id and final_entry.position=5
      where m.tournament_id=t.id and m.round=v_current_round and m.winner is not null and m.phase=''knockout'';
      if v_final_ready <> 4 then
        raise exception ''Les quatre demi-finalistes doivent envoyer leurs openings n°4 et n°5 avant le lancement des demi-finales (%/4 prêts)'',v_final_ready;
      end if;
    end if;

    with ranked as (
      select
        m.n,
        m.winner as previous_entry_id,';
  d := replace(d,old_text,new_text);
  if position('position = 4' in d)=0 then raise exception 'Impossible de localiser les openings de la finale'; end if;
  d := replace(d,'position = 4','position = 5');
  d := replace(d,'''opening'',4,''finished'',false,''stage'',''finals''','''opening'',5,''finished'',false,''stage'',''finals''');
  execute d;

  select pg_get_functiondef('public.app_admin_round_info(uuid)'::regprocedure) into d;
  old_text := '    ''next_opening'', case
      when r > 0
        and (select count(*) from public.matches where tournament_id = t.id and round = r) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and winner is not null) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and phase = ''knockout'') = 2
      then 4 else (r % 3) + 1 end,';
  if position(old_text in d)=0 then raise exception 'Impossible de localiser le prochain opening dans le suivi admin'; end if;
  new_text := '    ''next_opening'', case
      when r = 3
        and (select count(*) from public.matches where tournament_id = t.id and round = r) = 4
        and (select count(*) from public.matches where tournament_id = t.id and round = r and winner is not null) = 4
        and (select count(*) from public.matches where tournament_id = t.id and round = r and phase = ''knockout'') = 4
      then 4
      when r = 4
        and (select count(*) from public.matches where tournament_id = t.id and round = r) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and winner is not null) = 2
        and (select count(*) from public.matches where tournament_id = t.id and round = r and phase = ''knockout'') = 2
      then 5 else (r % 3) + 1 end,';
  d := replace(d,old_text,new_text);
  old_text := '''4'', (select count(*) from public.entries where tournament_id = t.id and position = 4)';
  if position(old_text in d)=0 then raise exception 'Impossible de localiser le compteur opening 4'; end if;
  d := replace(d,old_text,'''4'', (select count(*) from public.entries where tournament_id = t.id and position = 4),
      ''5'', (select count(*) from public.entries where tournament_id = t.id and position = 5)');
  execute d;
end
$migration$;
