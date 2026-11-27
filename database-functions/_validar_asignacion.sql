set check_function_bodies = false;

-- public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_perm_rol text[];
  v_malos    text[];
  v_zmalas   bigint[];
begin
  if p_rol_id is null or not exists (select 1 from public.roles where id = p_rol_id) then return jsonb_build_object('ok', false, 'error', 'rol_invalido'); end if;
  v_perm_rol := coalesce((select array_agg(permiso_clave) from public.rol_permisos where rol_id = p_rol_id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_perm_rol) x where not (x = any (p_perm_actor));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_rol', 'detalle', to_jsonb(v_malos)); end if;

  if p_todas then
    if not p_todas_actor then return jsonb_build_object('ok', false, 'error', 'sin_poder_zonas'); end if;
  else
    select array_agg(z) into v_zmalas from unnest(coalesce(p_zonas, '{}'::bigint[])) z where not exists (select 1 from public.zonas where id = z);
    if v_zmalas is not null then return jsonb_build_object('ok', false, 'error', 'zona_invalida', 'detalle', to_jsonb(v_zmalas)); end if;
    if not p_todas_actor then
      select array_agg(z) into v_zmalas from unnest(coalesce(p_zonas, '{}'::bigint[])) z where not (z = any (p_zonas_actor));
      if v_zmalas is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_zonas', 'detalle', to_jsonb(v_zmalas)); end if;
    end if;
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;
