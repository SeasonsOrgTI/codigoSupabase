set check_function_bodies = false;

-- public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a         record;
  t         record;
  v_r       jsonb;
  c         jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_nombre  text;
  v_rol     uuid;
  v_todas   boolean;
  v_zonas   bigint[];
  v_zonas_ant bigint[];
  v_activo  boolean;
  v_alcance boolean;
  v_rol_ant text;
  v_rol_nue text;
  v_accion  text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;

  v_r := public._puede_tocar(p_actor, p_objetivo);
  if v_r is not null then return v_r; end if;
  select * into a from public._perfil_alcance(p_actor);
  select * into t from public.perfiles where id = p_objetivo for update;
  v_zonas_ant := coalesce((select array_agg(zona_id order by zona_id) from public.usuario_zonas where usuario_id = p_objetivo), '{}'::bigint[]);
  v_zonas := v_zonas_ant;

  v_nombre := t.nombre; v_rol := t.rol_id; v_todas := t.todas_las_zonas; v_activo := t.activo;

  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') <> 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_nombre := btrim(c ->> 'nombre');
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  end if;
  if c ? 'rol_id' then
    if jsonb_typeof(c -> 'rol_id') <> 'string' or (c ->> 'rol_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('ok', false, 'error', 'rol_invalido'); end if;
    v_rol := (c ->> 'rol_id')::uuid;
  end if;
  if c ? 'todas_las_zonas' then
    if jsonb_typeof(c -> 'todas_las_zonas') <> 'boolean' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
    v_todas := (c ->> 'todas_las_zonas')::boolean;
  end if;
  if c ? 'zonas' then
    if jsonb_typeof(c -> 'zonas') <> 'array' or exists (select 1 from jsonb_array_elements(c -> 'zonas') e where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]+$') then
      return jsonb_build_object('ok', false, 'error', 'zona_invalida');
    end if;
    v_zonas := coalesce((select array_agg(distinct (e #>> '{}')::bigint order by (e #>> '{}')::bigint) from jsonb_array_elements(c -> 'zonas') e), '{}'::bigint[]);
  end if;
  if c ? 'activo' then
    if jsonb_typeof(c -> 'activo') <> 'boolean' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
    v_activo := (c ->> 'activo')::boolean;
  end if;
  if v_todas then v_zonas := '{}'::bigint[]; end if;

  v_alcance := v_rol is distinct from t.rol_id or v_todas is distinct from t.todas_las_zonas or v_zonas is distinct from v_zonas_ant;
  if v_alcance then
    v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, v_rol, v_todas, v_zonas);
    if v_r is not null then return v_r; end if;
  end if;

  if v_nombre is not distinct from t.nombre and not v_alcance and v_activo = t.activo then return jsonb_build_object('ok', true, 'sinCambios', true); end if;

  select nombre into v_rol_ant from public.roles where id = t.rol_id;
  select nombre into v_rol_nue from public.roles where id = v_rol;
  update public.perfiles set nombre = v_nombre, rol_id = v_rol, todas_las_zonas = v_todas, activo = v_activo, origen = 'panel', actualizado_el = now() where id = p_objetivo;
  if v_alcance then
    delete from public.usuario_zonas where usuario_id = p_objetivo;
    insert into public.usuario_zonas (usuario_id, zona_id) select p_objetivo, unnest(v_zonas);
  end if;
  v_accion := case when v_activo is distinct from t.activo and not v_activo then 'usuario_desactivado'
                   when v_activo is distinct from t.activo and v_activo then 'usuario_reactivado'
                   else 'usuario_editado' end;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, v_accion, 'usuario', p_objetivo::text, coalesce(v_nombre, t.email),
          jsonb_build_object(
            'email', t.email,
            'antes',   jsonb_build_object('nombre', t.nombre, 'rol', v_rol_ant, 'todasLasZonas', t.todas_las_zonas, 'zonas', to_jsonb(v_zonas_ant), 'activo', t.activo),
            'despues', jsonb_build_object('nombre', v_nombre, 'rol', v_rol_nue, 'todasLasZonas', v_todas, 'zonas', to_jsonb(v_zonas), 'activo', v_activo)));
  return jsonb_build_object('ok', true, 'sinCambios', false, 'activo', v_activo, 'accion', v_accion);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb) to service_role;
