set check_function_bodies = false;

-- public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a          record;
  v_rol        record;
  v_cambios    jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_actuales   text[];
  v_nuevos     text[];
  v_malos      text[];
  v_agregados  text[];
  v_quitados   text[];
  v_nombre     text;
  v_desc       text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;
  if jsonb_typeof(v_cambios) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;

  select * into v_rol from public.roles where id = p_rol_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if v_rol.es_sistema then return jsonb_build_object('ok', false, 'error', 'rol_sistema'); end if;
  if v_rol.id = v_a.rol_id then return jsonb_build_object('ok', false, 'error', 'rol_propio'); end if;

  v_actuales := coalesce((select array_agg(permiso_clave order by permiso_clave) from public.rol_permisos where rol_id = v_rol.id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_actuales) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_rol', 'detalle', to_jsonb(v_malos)); end if;

  -- nombre
  v_nombre := v_rol.nombre;
  if v_cambios ? 'nombre' then
    v_nombre := btrim(coalesce(v_cambios ->> 'nombre', ''));
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    if exists (select 1 from public.roles where lower(nombre) = lower(v_nombre) and id <> v_rol.id) then
      return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
    end if;
  end if;

  -- descripción
  v_desc := v_rol.descripcion;
  if v_cambios ? 'descripcion' then
    v_desc := nullif(btrim(coalesce(v_cambios ->> 'descripcion', '')), '');
    if char_length(coalesce(v_desc, '')) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  end if;

  -- permisos
  v_nuevos := v_actuales;
  if v_cambios ? 'permisos' then
    if jsonb_typeof(v_cambios -> 'permisos') <> 'array' then return jsonb_build_object('ok', false, 'error', 'permiso_invalido'); end if;
    v_nuevos := coalesce((select array_agg(distinct x order by x) from jsonb_array_elements_text(v_cambios -> 'permisos') x), '{}'::text[]);
    select array_agg(x) into v_malos from unnest(v_nuevos) x where not exists (select 1 from public.permisos where clave = x);
    if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'permiso_invalido', 'detalle', to_jsonb(v_malos)); end if;
    select array_agg(x) into v_malos from unnest(v_nuevos) x where not (x = any (v_a.permisos));
    if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder', 'detalle', to_jsonb(v_malos)); end if;
  end if;

  v_agregados := coalesce((select array_agg(x order by x) from unnest(v_nuevos) x where not (x = any (v_actuales))), '{}'::text[]);
  v_quitados  := coalesce((select array_agg(x order by x) from unnest(v_actuales) x where not (x = any (v_nuevos))), '{}'::text[]);

  if v_nombre = v_rol.nombre and v_desc is not distinct from v_rol.descripcion and cardinality(v_agregados) = 0 and cardinality(v_quitados) = 0 then
    return jsonb_build_object('ok', true, 'sinCambios', true);
  end if;

  update public.roles set nombre = v_nombre, descripcion = v_desc, actualizado_el = now() where id = v_rol.id;
  delete from public.rol_permisos where rol_id = v_rol.id and permiso_clave = any (v_quitados);
  insert into public.rol_permisos (rol_id, permiso_clave) select v_rol.id, unnest(v_agregados);
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_editado', 'rol', v_rol.id::text, v_nombre,
          jsonb_build_object(
            'antes',      jsonb_build_object('nombre', v_rol.nombre, 'descripcion', v_rol.descripcion),
            'despues',    jsonb_build_object('nombre', v_nombre, 'descripcion', v_desc),
            'agregados',  to_jsonb(v_agregados),
            'quitados',   to_jsonb(v_quitados)));

  return jsonb_build_object('ok', true, 'sinCambios', false, 'agregados', to_jsonb(v_agregados), 'quitados', to_jsonb(v_quitados));
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb) to service_role;
