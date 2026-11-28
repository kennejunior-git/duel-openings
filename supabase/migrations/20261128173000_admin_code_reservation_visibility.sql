
create or replace function public.app_admin_codes(p_admin_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if not exists(select 1 from public.codes where id=p_admin_id and active and role='admin') then
    raise exception 'Admin requis';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id',c.id,'code',c.code,'role',c.role,'pseudo',c.pseudo,'active',c.active,
      'created_at',c.created_at,'used_at',c.used_at,
      'reserved_by',c.reserved_by,'reserved_at',c.reserved_at,
      'reserved_by_pseudo',a.pseudo,'reserved_by_me',(c.reserved_by=p_admin_id)
    ) order by c.created_at desc)
    from public.codes c
    left join public.codes a on a.id=c.reserved_by
  ),'[]'::jsonb);
end
$function$;

create or replace function public.app_reserve_code(p_admin_id uuid, p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare c public.codes%rowtype;
begin
  if not exists(select 1 from public.codes where id=p_admin_id and active and role='admin') then
    raise exception 'Admin requis';
  end if;
  update public.codes
     set reserved_by=p_admin_id, reserved_at=coalesce(reserved_at,now())
   where id=p_id and id <> p_admin_id and active and used_at is null
     and (reserved_by is null or reserved_by=p_admin_id)
  returning * into c;
  if not found then
    raise exception 'Ce code est déjà réservé, utilisé ou désactivé par un autre administrateur.';
  end if;
  return jsonb_build_object('ok',true,'reserved_by',c.reserved_by,'reserved_at',c.reserved_at);
end
$function$;

create or replace function public.app_delete_code(p_admin_id uuid, p_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if not exists(select 1 from public.codes where id=p_admin_id and active and role='admin') then
    raise exception 'Admin requis';
  end if;
  if p_id = p_admin_id then
    raise exception 'Impossible de supprimer le code de la session administrateur';
  end if;
  if not exists(select 1 from public.codes where id=p_id and used_at is null) then
    raise exception 'Seuls les codes jamais utilisés peuvent être supprimés';
  end if;
  if exists(select 1 from public.codes where id=p_id and reserved_by is not null) then
    raise exception 'Un code réservé doit être libéré avant sa suppression';
  end if;
  delete from public.codes where id=p_id and used_at is null and reserved_by is null;
  if not found then raise exception 'Code introuvable, réservé ou déjà utilisé'; end if;
end
$function$;
