set check_function_bodies = false;

-- public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  t        record;
  v_r      jsonb;
  v_nombre text := nullif(btrim(coalesce(p_nombre, '')), '');
  v_todas  boolean := coalesce(p_todas, false);
  v_zonas  bigint[];
  v_rol    text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  -- solo una persona recién creada y todavía sin tocar (perfil automático con el rol de sistema)
  select * into t from public.perfiles where id = p_objetivo for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if t.origen <> 'automatico' or not exists (select 1 from public.roles where id = t.rol_id and es_sistema) then return jsonb_build_object('ok', false, 'error', 'no_es_nuevo'); end if;

  if v_nombre is not null and (char_length(v_nombre) < 2 or char_length(v_nombre) > 100) then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  v_zonas := coalesce((select array_agg(distinct z order by z) from unnest(coalesce(p_zonas, '{}'::bigint[])) z), '{}'::bigint[]);
  v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, p_rol_id, v_todas, v_zonas);
  if v_r is not null then return v_r; end if;
  if v_todas then v_zonas := '{}'::bigint[]; end if;

  update public.perfiles
     set nombre = coalesce(v_nombre, nombre), rol_id = p_rol_id, todas_las_zonas = v_todas, origen = 'panel',
         creado_por = p_actor, cambiar_password = true, activo = true, actualizado_el = now()
   where id = p_objetivo;
  insert into public.usuario_zonas (usuario_id, zona_id) select p_objetivo, unnest(v_zonas);
  select nombre into v_rol from public.roles where id = p_rol_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'usuario_creado', 'usuario', p_objetivo::text, coalesce(v_nombre, t.nombre, t.email),
          jsonb_build_object('email', t.email, 'rol', v_rol, 'todasLasZonas', v_todas, 'zonas', to_jsonb(v_zonas)));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;
