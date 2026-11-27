set check_function_bodies = false;

-- public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a   record;
  v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, p_rol_id, coalesce(p_todas, false), p_zonas);
  return coalesce(v_r, jsonb_build_object('ok', true));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;
