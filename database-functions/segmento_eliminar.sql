set check_function_bodies = false;

-- public.segmento_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.segmento_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; t record;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.segmentos_cliente where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  delete from public.segmentos_cliente where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_eliminado', 'segmento', p_id::text, t.nombre, jsonb_build_object('modo', t.modo, 'reglas', t.reglas));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.segmento_eliminar(p_actor uuid, p_id bigint) to service_role;
