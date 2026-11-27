set check_function_bodies = false;

-- public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb)
CREATE OR REPLACE FUNCTION public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_visibles bigint;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) or not ('clientes.exportar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if p_filtros is not null and (jsonb_typeof(p_filtros) <> 'object' or length(p_filtros::text) > 2000) then return jsonb_build_object('ok', false, 'error', 'filtros_invalidos'); end if;
  select count(*) into v_visibles from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id where a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas));
  if p_filas is null or p_con_correo is null or p_filas < 1 or p_con_correo < 0 or p_con_correo > p_filas or p_filas > v_visibles then return jsonb_build_object('ok', false, 'error', 'filas_invalidas'); end if;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'clientes_exportados', 'cliente', null, case when p_filtros ->> 'destino' = 'Excel' then 'Excel' else 'HubSpot' end,
          jsonb_build_object('filas', p_filas, 'conCorreo', p_con_correo, 'filtros', coalesce(p_filtros, '{}'::jsonb) - 'destino' - 'lineas', 'lineas', p_filtros -> 'lineas'));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb) from public, anon, authenticated, service_role;
grant execute on function public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb) to service_role;
