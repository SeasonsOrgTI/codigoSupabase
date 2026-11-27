set check_function_bodies = false;

-- public.segmentos_catalogo(p_actor uuid)
CREATE OR REPLACE FUNCTION public.segmentos_catalogo(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_col jsonb; v_tot bigint;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select count(*), coalesce((select jsonb_agg(c order by n desc, c) from (select mode() within group (order by btrim(b2.colonia)) as c, count(*) as n from public._clientes_base(a.todas, a.zonas) b2 where b2.colonia_n is not null group by b2.colonia_n order by count(*) desc, min(b2.colonia) limit 500) q), '[]'::jsonb)
    into v_tot, v_col from public._clientes_base(a.todas, a.zonas);
  return jsonb_build_object('ok', true, 'totalClientes', v_tot, 'colonias', v_col,
    'zonas', (select coalesce(jsonb_agg(jsonb_build_object('id', z.id, 'nombre', z.nombre) order by z.nombre), '[]'::jsonb) from public.zonas z),
    'sucursales', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'zonaId', s.zona_id, 'cadena', s.cadena) order by s.nombre), '[]'::jsonb) from public.sucursales s),
    'cadenas', (select coalesce(jsonb_agg(c order by c), '[]'::jsonb) from (select distinct btrim(s.cadena) as c from public.sucursales s where nullif(btrim(s.cadena), '') is not null) q),
    'yo', jsonb_build_object('puedeGestionar', ('segmentos.gestionar' = any (a.permisos)) and a.todas, 'puedeExportar', 'clientes.exportar' = any (a.permisos), 'todasLasZonas', a.todas));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmentos_catalogo(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.segmentos_catalogo(p_actor uuid) to service_role;
