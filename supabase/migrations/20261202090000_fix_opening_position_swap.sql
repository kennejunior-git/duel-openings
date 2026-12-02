alter table public.entries
  drop constraint if exists entries_position_check;

alter table public.entries
  add constraint entries_position_check
  check ("position" between 1 and 4);

create or replace function public.app_swap_entries(p_code_id uuid, p_a integer, p_b integer)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  t public.tournaments%rowtype;
  ea public.entries%rowtype;
  eb public.entries%rowtype;
  locked_count integer;
begin
  if not exists (
    select 1 from public.codes
    where id = p_code_id and active and role = 'participant'
  ) then
    raise exception 'Participant requis';
  end if;

  if p_a not between 1 and 3 or p_b not between 1 and 3 or p_a = p_b then
    raise exception 'Positions invalides';
  end if;

  select * into t
  from public.tournaments
  where status = 'upload'
  order by created_at desc
  limit 1;

  if t.id is null then
    raise exception 'Envoi fermé';
  end if;

  perform 1
  from public.entries
  where tournament_id = t.id
    and code_id = p_code_id
    and position in (p_a, p_b)
  order by id
  for update;

  select count(*) into locked_count
  from public.entries
  where tournament_id = t.id
    and code_id = p_code_id
    and position in (p_a, p_b);

  if locked_count <> 2 then
    raise exception 'Openings introuvables';
  end if;

  select * into ea
  from public.entries
  where tournament_id = t.id and code_id = p_code_id and position = p_a;

  select * into eb
  from public.entries
  where tournament_id = t.id and code_id = p_code_id and position = p_b;

  update public.entries set position = 4 where id = ea.id;
  update public.entries set position = p_a where id = eb.id;
  update public.entries set position = p_b where id = ea.id;
end
$function$;
