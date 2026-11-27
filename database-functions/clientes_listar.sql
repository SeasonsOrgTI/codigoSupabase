set check_function_bodies = false;

-- public.clientes_listar(p_actor uuid)
CREATE OR REPLACE FUNCTION public.clientes_listar(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  v_tz constant text := 'America/Mexico_City';
  v_prom boolean;
  v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_prom := 'promovendedoras.ver' = any (a.permisos);

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'nombre', x.nombre, 'telefono', x.telefono, 'correo', x.correo, 'codigoPostal', x.codigo_postal, 'colonia', x.colonia,
           'nombreTicket', x.nombre_ticket, 'creadoEl', x.creado_el, 'promovendedoraId', case when v_prom then x.pid end, 'promovendedora', x.promo,
           'zonaId', x.zid, 'zona', x.zona, 'compras', x.compras, 'totalGastado', x.monto, 'ultimaCompra', x.ultima, 'primeraCompra', x.primera,
           'sucursalFavorita', x.fav,
           'productos', coalesce(x.productos, '[]'::jsonb), 'productosTotal', coalesce(x.productos_total, 0))
         order by x.creado_el desc, x.id desc), '[]'::jsonb)
    into v_res
    from (
      select cl.id, cl.nombre, cl.telefono, cl.correo, cl.codigo_postal, cl.colonia, cl.nombre_ticket, cl.creado_el,
             p.id as pid, p.nombre as promo, z.id as zid, z.nombre as zona,
             coalesce(m.compras, 0) as compras, coalesce(m.monto, 0) as monto, m.ultima, m.primera, f.nombre as fav, pd.productos, pd.total as productos_total
        from public.clientes cl
        join public.promovendedoras p on p.id = cl.promovendedora_registro_id
        left join public.zonas z on z.id = p.zona_id
        left join (
          select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto,
                 max((t.creado_el at time zone v_tz)::date) as ultima, min((t.creado_el at time zone v_tz)::date) as primera
            from public.tickets t where t.cliente_id is not null group by t.cliente_id
        ) m on m.cliente_id = cl.id
        left join (
          select distinct on (q.cliente_id) q.cliente_id, q.nombre
            from (select t.cliente_id, s.nombre, count(*) as n, sum(t.monto_total) as mt
                    from public.tickets t join public.sucursales s on s.id = t.sucursal_id
                   where t.cliente_id is not null group by t.cliente_id, s.id, s.nombre) q
           order by q.cliente_id, q.n desc, q.mt desc, q.nombre
        ) f on f.cliente_id = cl.id
        left join (
          -- los 3 productos que compró más recientemente (con cuántas piezas en total) y cuántos productos distintos ha comprado
          select q.cliente_id, jsonb_agg(jsonb_build_object('nombre', q.nombre, 'piezas', q.piezas) order by q.rn) filter (where q.rn <= 3) as productos, max(q.rn) as total
            from (select a2.cliente_id, a2.nombre, a2.piezas, row_number() over (partition by a2.cliente_id order by a2.ultima desc, a2.nombre) as rn
                    from (select t.cliente_id, (array_agg(ti.nombre order by t.creado_el desc))[1] as nombre, sum(ti.cantidad) as piezas, max(t.creado_el) as ultima
                            from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
                           where t.cliente_id is not null group by t.cliente_id, lower(regexp_replace(btrim(ti.nombre), '\s+', ' ', 'g'))) a2) q
           group by q.cliente_id
        ) pd on pd.cliente_id = cl.id
       where a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas))
    ) x;

  return jsonb_build_object('ok', true, 'clientes', v_res);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_listar(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.clientes_listar(p_actor uuid) to service_role;
