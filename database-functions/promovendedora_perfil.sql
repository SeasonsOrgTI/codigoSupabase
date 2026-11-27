set check_function_bodies = false;

-- public.promovendedora_perfil(p_actor uuid, p_id text)
CREATE OR REPLACE FUNCTION public.promovendedora_perfil(p_actor uuid, p_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record; v_suc jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select pr.id, pr.nombre, pr.telefono, pr.estatus, pr.zona_id, z.nombre as zona, pr.supervisora_id, sp.nombre as supervisora
    into p from public.promovendedoras pr left join public.zonas z on z.id = pr.zona_id left join public.supervisoras sp on sp.id = pr.supervisora_id where pr.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena, 'zonaId', s.zona_id, 'zona', zs.nombre) order by s.nombre), '[]'::jsonb) into v_suc
    from (select distinct sucursal_id from public.promovendedora_sucursal where promovendedora_id = p_id and estatus = 'activa') x
    join public.sucursales s on s.id = x.sucursal_id left join public.zonas zs on zs.id = s.zona_id;
  return jsonb_build_object('ok', true,
    'promovendedora', jsonb_build_object('id', p.id, 'nombre', p.nombre, 'telefono', p.telefono, 'estatus', p.estatus, 'zonaId', p.zona_id, 'zona', p.zona, 'supervisoraId', p.supervisora_id, 'supervisora', p.supervisora),
    'sucursales', v_suc,
    'permisos', jsonb_build_object('ventas', 'ventas.ver' = any (a.permisos), 'visitas', 'promovendedoras.visitas' = any (a.permisos), 'gestionar', 'promovendedoras.gestionar' = any (a.permisos)));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_perfil(p_actor uuid, p_id text) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_perfil(p_actor uuid, p_id text) to service_role;
