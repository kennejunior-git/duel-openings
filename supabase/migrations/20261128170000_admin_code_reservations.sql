alter table public.codes
  add column if not exists reserved_by uuid references public.codes(id) on delete set null,
  add column if not exists reserved_at timestamptz;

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
      'reserved_by_pseudo',a.pseudo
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

create or replace function public.app_release_code(p_admin_id uuid, p_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if not exists(select 1 from public.codes where id=p_admin_id and active and role='admin') then
    raise exception 'Admin requis';
  end if;
  update public.codes set reserved_by=null, reserved_at=null
   where id=p_id and reserved_by=p_admin_id and used_at is null;
  if not found then raise exception 'Tu ne peux libérer que tes propres réservations non utilisées.'; end if;
end
$function$;
