set check_function_bodies = false;

-- public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date)
CREATE OR REPLACE FUNCTION public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record; v_v jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into p from public.promovendedoras where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 400 then return jsonb_build_object('ok', false, 'error', 'rango_invalido'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'sucursalId', v.sucursal_id, 'sucursal', s.nombre, 'fecha', v.fecha, 'horaInicio', left(v.hora_inicio::text, 5), 'horaFin', left(v.hora_fin::text, 5), 'nota', v.nota) order by v.fecha, v.hora_inicio), '[]'::jsonb) into v_v
    from public.promovendedora_visitas v join public.sucursales s on s.id = v.sucursal_id
   where v.promovendedora_id = p_id and v.fecha between p_desde and p_hasta;
  return jsonb_build_object('ok', true, 'visitas', v_v);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date) from public, anon, authenticated, service_role;
grant execute on function public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date) to service_role;
