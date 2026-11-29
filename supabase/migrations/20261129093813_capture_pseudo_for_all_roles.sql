CREATE OR REPLACE FUNCTION public.app_login(p_code text, p_pseudo text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.codes%rowtype;
begin
  select * into c
  from public.codes
  where code = upper(trim(p_code)) and active = true;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'Code invalide ou désactivé.');
  end if;

  if coalesce(trim(c.pseudo), '') = '' then
    if coalesce(trim(p_pseudo), '') = '' then
      return jsonb_build_object('ok', false, 'needPseudo', true);
    end if;

    if char_length(trim(p_pseudo)) > 24 then
      return jsonb_build_object('ok', false, 'error', 'Pseudo trop long.');
    end if;

    update public.codes
    set pseudo = trim(p_pseudo), used_at = coalesce(used_at, now())
    where id = c.id
    returning * into c;
  elsif coalesce(trim(p_pseudo), '') <> '' and c.pseudo <> trim(p_pseudo) then
    return jsonb_build_object('ok', false, 'error', 'Ce code est déjà associé à un autre pseudo.');
  end if;

  update public.codes
  set used_at = coalesce(used_at, now())
  where id = c.id;

  return jsonb_build_object(
    'ok', true,
    'id', c.id,
    'role', c.role,
    'pseudo', coalesce(c.pseudo, c.role)
  );
end
$function$
;