set check_function_bodies = false;

-- public.crear_perfil_sin_acceso()
CREATE OR REPLACE FUNCTION public.crear_perfil_sin_acceso()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rol uuid;
begin
  select id into v_rol from public.roles where es_sistema and nombre = 'Sin acceso';
  if v_rol is null then
    return new;  -- no debería pasar; no se bloquea el alta
  end if;
  insert into public.perfiles (id, email, nombre, rol_id, origen)
  values (
    new.id,
    coalesce(new.email, 'sin-correo-' || new.id),
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'nombre'), ''), new.email),
    v_rol,
    'automatico'
  )
  on conflict (id) do nothing;
  return new;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.crear_perfil_sin_acceso() from public, anon, authenticated, service_role;
grant execute on function public.crear_perfil_sin_acceso() to public;
grant execute on function public.crear_perfil_sin_acceso() to anon;
grant execute on function public.crear_perfil_sin_acceso() to authenticated;
grant execute on function public.crear_perfil_sin_acceso() to service_role;
