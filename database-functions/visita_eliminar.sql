set check_function_bodies = false;

-- public.visita_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.visita_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; t record; p record; v_sn text;
begin
  perform pg_advisory_xact_lock(hashtext('visitas'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.visitas' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public.promovendedora_visitas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  select * into p from public.promovendedoras where id = t.promovendedora_id;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select nombre into v_sn from public.sucursales where id = t.sucursal_id;
  delete from public.promovendedora_visitas where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'visita_eliminada', 'promovendedora', p.id, p.nombre,
          jsonb_build_object('antes', jsonb_build_object('sucursal', v_sn, 'fecha', t.fecha, 'horario', left(t.hora_inicio::text, 5) || '–' || left(t.hora_fin::text, 5), 'nota', t.nota)));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visita_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.visita_eliminar(p_actor uuid, p_id bigint) to service_role;
