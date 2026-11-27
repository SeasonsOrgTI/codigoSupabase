set check_function_bodies = false;

-- public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb)
CREATE OR REPLACE FUNCTION public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_n text := public._cat_nombre(p_nombre); v_d text := nullif(btrim(coalesce(p_descripcion, '')), ''); v_pred jsonb; v_id bigint;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if v_n is null or char_length(v_n) not between 2 and 80 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if v_d is not null and char_length(v_d) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  if p_reglas is null or jsonb_typeof(p_reglas) <> 'array' or jsonb_array_length(p_reglas) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_reglas'); end if;
  v_pred := public._segmento_predicado(p_reglas, p_modo);
  if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  if exists (select 1 from public.segmentos_cliente where lower(nombre) = lower(v_n)) then return jsonb_build_object('ok', false, 'error', 'nombre_repetido'); end if;
  if (select count(*) from public.segmentos_cliente) >= 60 then return jsonb_build_object('ok', false, 'error', 'demasiados_segmentos'); end if;
  insert into public.segmentos_cliente (nombre, descripcion, modo, reglas, creado_por, actualizado_por) values (v_n, v_d, p_modo, p_reglas, p_actor, p_actor) returning id into v_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_creado', 'segmento', v_id::text, v_n, jsonb_build_object('modo', p_modo, 'reglas', p_reglas));
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb) from public, anon, authenticated, service_role;
grant execute on function public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb) to service_role;
