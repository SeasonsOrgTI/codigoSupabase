set check_function_bodies = false;

-- public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; t record; c jsonb := coalesce(p_cambios, '{}'::jsonb); v_n text; v_d text; v_modo text; v_reglas jsonb; v_pred jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.segmentos_cliente where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  v_n := t.nombre; v_d := t.descripcion; v_modo := t.modo; v_reglas := t.reglas;
  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') <> 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_n := public._cat_nombre(c ->> 'nombre');
    if v_n is null or char_length(v_n) not between 2 and 80 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    if exists (select 1 from public.segmentos_cliente x where lower(x.nombre) = lower(v_n) and x.id <> p_id) then return jsonb_build_object('ok', false, 'error', 'nombre_repetido'); end if;
  end if;
  if c ? 'descripcion' then
    if coalesce(jsonb_typeof(c -> 'descripcion'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
    v_d := nullif(btrim(coalesce(c ->> 'descripcion', '')), '');
    if v_d is not null and char_length(v_d) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  end if;
  if c ? 'modo' then v_modo := case when jsonb_typeof(c -> 'modo') = 'string' then c ->> 'modo' end; end if;
  if c ? 'reglas' then v_reglas := c -> 'reglas'; end if;
  if (c ? 'modo' or c ? 'reglas') then
    if v_reglas is null or jsonb_typeof(v_reglas) <> 'array' or jsonb_array_length(v_reglas) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_reglas'); end if;
    v_pred := public._segmento_predicado(v_reglas, v_modo);
    if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  end if;
  if v_n = t.nombre and v_d is not distinct from t.descripcion and v_modo = t.modo and v_reglas = t.reglas then return jsonb_build_object('ok', true, 'sinCambios', true); end if;
  update public.segmentos_cliente set nombre = v_n, descripcion = v_d, modo = v_modo, reglas = v_reglas, actualizado_por = p_actor, actualizado_el = now() where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_editado', 'segmento', p_id::text, v_n,
          jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre, 'modo', t.modo, 'reglas', t.reglas), 'despues', jsonb_build_object('nombre', v_n, 'modo', v_modo, 'reglas', v_reglas)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb) to service_role;
