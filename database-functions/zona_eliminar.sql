set check_function_bodies = false;

-- public.zona_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.zona_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a    record;
  t    record;
  n_s  bigint; n_p bigint; n_v bigint; n_u bigint;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.zonas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;

  select count(*) into n_s from public.sucursales where zona_id = p_id;
  select count(*) into n_p from public.promovendedoras where zona_id = p_id;
  select count(*) into n_v from public.supervisoras where zona_id = p_id;
  select count(*) into n_u from public.usuario_zonas where zona_id = p_id;
  if n_s + n_p + n_v + n_u > 0 then
    return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre, 'sucursales', n_s, 'promovendedoras', n_p, 'supervisoras', n_v, 'usuarios', n_u));
  end if;

  delete from public.zonas where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'zona_eliminada', 'zona', p_id::text, t.nombre, jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre)));
  return jsonb_build_object('ok', true);
exception
  when foreign_key_violation then return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.zona_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.zona_eliminar(p_actor uuid, p_id bigint) to service_role;
