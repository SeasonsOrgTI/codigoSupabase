set check_function_bodies = false;

-- public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[])
CREATE OR REPLACE FUNCTION public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a      record;
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_desc   text := nullif(btrim(coalesce(p_descripcion, '')), '');
  v_perm   text[];
  v_malos  text[];
  v_id     uuid;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  if char_length(v_nombre) < 2 or char_length(v_nombre) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if char_length(coalesce(v_desc, '')) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;

  v_perm := coalesce((select array_agg(distinct x order by x) from unnest(coalesce(p_permisos, '{}'::text[])) x), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_perm) x where not exists (select 1 from public.permisos where clave = x);
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'permiso_invalido', 'detalle', to_jsonb(v_malos)); end if;
  select array_agg(x) into v_malos from unnest(v_perm) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder', 'detalle', to_jsonb(v_malos)); end if;

  if exists (select 1 from public.roles where lower(nombre) = lower(v_nombre)) then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado'); end if;

  insert into public.roles (nombre, descripcion, creado_por) values (v_nombre, v_desc, p_actor) returning id into v_id;
  insert into public.rol_permisos (rol_id, permiso_clave) select v_id, unnest(v_perm);
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_creado', 'rol', v_id::text, v_nombre, jsonb_build_object('descripcion', v_desc, 'permisos', to_jsonb(v_perm)));

  return jsonb_build_object('ok', true, 'id', v_id);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[]) from public, anon, authenticated, service_role;
grant execute on function public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[]) to service_role;
