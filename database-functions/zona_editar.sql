set check_function_bodies = false;

-- public.zona_editar(p_actor uuid, p_id bigint, p_nombre text)
CREATE OR REPLACE FUNCTION public.zona_editar(p_actor uuid, p_id bigint, p_nombre text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  t      record;
  v_nom  text := regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g');
  v_dup  record;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.zonas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if char_length(v_nom) < 2 or char_length(v_nom) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if v_nom = t.nombre then return jsonb_build_object('ok', true, 'sinCambios', true); end if;
  select id, nombre into v_dup from public.zonas where _cat_clave(nombre) = _cat_clave(v_nom) and id <> p_id limit 1;
  if found then return jsonb_build_object('ok', false, 'error', 'nombre_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;

  update public.zonas set nombre = v_nom, actualizado_el = now() where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'zona_editada', 'zona', p_id::text, v_nom, jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre), 'despues', jsonb_build_object('nombre', v_nom)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.zona_editar(p_actor uuid, p_id bigint, p_nombre text) from public, anon, authenticated, service_role;
grant execute on function public.zona_editar(p_actor uuid, p_id bigint, p_nombre text) to service_role;
