set check_function_bodies = false;

-- public.rol_eliminar(p_actor uuid, p_rol_id uuid)
CREATE OR REPLACE FUNCTION public.rol_eliminar(p_actor uuid, p_rol_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a        record;
  v_rol      record;
  v_actuales text[];
  v_malos    text[];
  v_n        integer;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  select * into v_rol from public.roles where id = p_rol_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if v_rol.es_sistema then return jsonb_build_object('ok', false, 'error', 'rol_sistema'); end if;
  if v_rol.id = v_a.rol_id then return jsonb_build_object('ok', false, 'error', 'rol_propio'); end if;

  v_actuales := coalesce((select array_agg(permiso_clave order by permiso_clave) from public.rol_permisos where rol_id = v_rol.id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_actuales) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_rol', 'detalle', to_jsonb(v_malos)); end if;

  select count(*) into v_n from public.perfiles where rol_id = v_rol.id;
  if v_n > 0 then return jsonb_build_object('ok', false, 'error', 'con_usuarios', 'detalle', v_n); end if;

  delete from public.roles where id = v_rol.id;   -- sus permisos se borran en cascada
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_eliminado', 'rol', v_rol.id::text, v_rol.nombre,
          jsonb_build_object('descripcion', v_rol.descripcion, 'permisos', to_jsonb(v_actuales)));

  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_eliminar(p_actor uuid, p_rol_id uuid) from public, anon, authenticated, service_role;
grant execute on function public.rol_eliminar(p_actor uuid, p_rol_id uuid) to service_role;
