set check_function_bodies = false;

-- public.sucursal_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.sucursal_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  t      record;
  n_t    bigint; n_a bigint; n_i bigint;
  v_zn   text; v_sp text;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public.sucursales where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (t.zona_id is null or not (t.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  select count(*) into n_t from public.tickets where sucursal_id = p_id or sucursal_secundaria_id = p_id;
  select count(*) into n_a from public.promovendedora_sucursal where sucursal_id = p_id and estatus = 'activa';
  if n_t + n_a > 0 then
    return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre, 'tickets', n_t, 'promovendedoras', n_a));
  end if;

  delete from public.promovendedora_sucursal where sucursal_id = p_id;
  get diagnostics n_i = row_count;
  delete from public.sucursales where id = p_id;
  select nombre into v_zn from public.zonas where id = t.zona_id;
  select nombre into v_sp from public.supervisoras where id = t.supervisora_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'sucursal_eliminada', 'sucursal', p_id::text, t.nombre,
          jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre, 'cadena', t.cadena, 'zona', v_zn, 'supervisora', v_sp, 'nombreSellout', t.nombre_sellout, 'codigoPostal', t.codigo_postal),
                             'asignacionesInactivasEliminadas', n_i));
  return jsonb_build_object('ok', true);
exception
  when foreign_key_violation then return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sucursal_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.sucursal_eliminar(p_actor uuid, p_id bigint) to service_role;
