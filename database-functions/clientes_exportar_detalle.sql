set check_function_bodies = false;

-- public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[])
CREATE OR REPLACE FUNCTION public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; v_tz constant text := 'America/Mexico_City'; v_ids bigint[]; v_vistos bigint; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) or not ('clientes.exportar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_ids := coalesce(array(select distinct x from unnest(coalesce(p_ids, '{}'::bigint[])) x where x is not null), '{}'::bigint[]);
  if cardinality(v_ids) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_clientes'); end if;
  if cardinality(v_ids) > 1000 then return jsonb_build_object('ok', false, 'error', 'demasiados_ids'); end if;

  select count(*) into v_vistos from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id
   where cl.id = any (v_ids) and (a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas)));

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', cl.id, 'nombre', cl.nombre, 'telefono', cl.telefono, 'correo', cl.correo, 'codigoPostal', cl.codigo_postal, 'colonia', cl.colonia, 'zona', z.nombre, 'promovendedora', p.nombre,
           'compras', coalesce(m.compras, 0), 'totalGastado', coalesce(m.monto, 0), 'primeraCompra', m.primera, 'ultimaCompra', m.ultima,
           'lineas', coalesce(l.lineas, '[]'::jsonb)) order by cl.creado_el desc, cl.id desc), '[]'::jsonb)
    into v_res
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
    left join (select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto, min((t.creado_el at time zone v_tz)::date) as primera, max((t.creado_el at time zone v_tz)::date) as ultima
                 from public.tickets t where t.cliente_id = any (v_ids) group by t.cliente_id) m on m.cliente_id = cl.id
    left join (select t.cliente_id, jsonb_agg(jsonb_build_object(
                       'ticket', t.id, 'fecha', (t.creado_el at time zone v_tz)::date, 'hora', to_char(t.creado_el at time zone v_tz, 'HH24:MI'), 'sucursal', s.nombre, 'vendedora', pv.nombre,
                       'plan', nullif(btrim(t.meses_sin_intereses), ''), 'totalTicket', t.monto_total,
                       'producto', ti.nombre, 'sku', ti.sku, 'marca', coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar'), 'cantidad', ti.cantidad,
                       'precioUnitario', case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end,
                       'descuento', coalesce(ti.descuento_liverpool, 0), 'totalLinea', ti.precio_total) order by t.creado_el desc, t.id desc, ti.nombre, ti.id) as lineas
                 from public.tickets t
                 join public.ticket_item ti on ti.ticket_id = t.id
                 left join public.sucursales s on s.id = t.sucursal_id left join public.promovendedoras pv on pv.id = t.promovendedora_id
                where t.cliente_id = any (v_ids) group by t.cliente_id) l on l.cliente_id = cl.id
   where cl.id = any (v_ids) and (a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas)));

  return jsonb_build_object('ok', true, 'omitidos', cardinality(v_ids) - v_vistos, 'clientes', v_res);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[]) to service_role;
