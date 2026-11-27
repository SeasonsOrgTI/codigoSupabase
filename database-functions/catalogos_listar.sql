set check_function_bodies = false;

-- public.catalogos_listar(p_actor uuid)
CREATE OR REPLACE FUNCTION public.catalogos_listar(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a     record;
  v_z   jsonb;
  v_s   jsonb;
  v_sup jsonb;
  v_cad jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', z.id, 'nombre', z.nombre,
           'sucursales', (select count(*) from public.sucursales s where s.zona_id = z.id),
           'promovendedoras', (select count(*) from public.promovendedoras p where p.zona_id = z.id),
           'supervisoras', (select count(*) from public.supervisoras v where v.zona_id = z.id),
           'usuarios', (select count(*) from public.usuario_zonas u where u.zona_id = z.id)) order by z.nombre), '[]'::jsonb)
    into v_z
    from public.zonas z where a.todas or z.id = any (a.zonas);

  with tk as (
         select id, sum(n)::bigint as n
           from (select sucursal_id as id, count(*) as n from public.tickets where sucursal_id is not null group by 1
                 union all
                 select sucursal_secundaria_id, count(*) from public.tickets where sucursal_secundaria_id is not null group by 1) x
          group by id),
       asg as (select sucursal_id as id, count(*) as n from public.promovendedora_sucursal where estatus = 'activa' group by 1),
       so as (select distinct lower(btrim(tienda)) as t from public.sellout_liverpool)
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', s.id, 'nombre', s.nombre, 'cadena', s.cadena, 'zonaId', s.zona_id, 'zona', z.nombre,
           'supervisoraId', s.supervisora_id, 'supervisora', v.nombre, 'nombreSellout', s.nombre_sellout, 'codigoPostal', s.codigo_postal,
           'promovendedorasActivas', coalesce(asg.n, 0), 'tickets', coalesce(tk.n, 0),
           'sellout', (s.nombre_sellout is not null and exists (select 1 from so where so.t = lower(btrim(s.nombre_sellout))))) order by s.nombre), '[]'::jsonb)
    into v_s
    from public.sucursales s
    left join public.zonas z on z.id = s.zona_id
    left join public.supervisoras v on v.id = s.supervisora_id
    left join tk on tk.id = s.id
    left join asg on asg.id = s.id
   where a.todas or (s.zona_id is not null and s.zona_id = any (a.zonas));

  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'nombre', v.nombre, 'zonaId', v.zona_id, 'activa', v.estatus = 'activa') order by v.nombre), '[]'::jsonb) into v_sup from public.supervisoras v;
  select coalesce(jsonb_agg(distinct s.cadena order by s.cadena), '[]'::jsonb) into v_cad from public.sucursales s where s.cadena is not null and btrim(s.cadena) <> '';

  return jsonb_build_object('ok', true, 'zonas', v_z, 'sucursales', v_s, 'supervisoras', v_sup, 'cadenas', v_cad,
                            'puedeGestionar', 'catalogos.gestionar' = any (a.permisos),
                            'puedeGestionarZonas', ('catalogos.gestionar' = any (a.permisos)) and a.todas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.catalogos_listar(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.catalogos_listar(p_actor uuid) to service_role;
