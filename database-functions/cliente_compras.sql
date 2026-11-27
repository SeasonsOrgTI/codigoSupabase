set check_function_bodies = false;

-- public.cliente_compras(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.cliente_compras(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; c record; v_tz constant text := 'America/Mexico_City'; v_fotos boolean; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select cl.id, p.zona_id as promo_zona_id into c from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id where cl.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (c.promo_zona_id is null or not (c.promo_zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  v_fotos := 'clientes.fotos' = any (a.permisos);

  select jsonb_build_object(
           'ticketsTotal', (select count(*) from public.tickets t where t.cliente_id = p_id),
           'resumen', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(t.monto_total), 0)) from public.tickets t where t.cliente_id = p_id),
           'tickets', coalesce(jsonb_agg(jsonb_build_object(
               'id', x.id, 'fecha', (x.creado_el at time zone v_tz)::date, 'hora', to_char(x.creado_el at time zone v_tz, 'HH24:MI'), 'monto', x.monto_total,
               'sucursal', x.sucursal, 'zona', x.zona, 'vendedora', x.vendedora, 'plan', nullif(btrim(x.meses_sin_intereses), ''),
               'urlImagen', case when v_fotos then x.url_imagen end,
               'items', (select coalesce(jsonb_agg(jsonb_build_object(
                           'nombre', ti.nombre, 'sku', ti.sku, 'marca', coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar'), 'cantidad', ti.cantidad,
                           'precioUnitario', case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end,
                           'descuento', coalesce(ti.descuento_liverpool, 0), 'precioTotal', ti.precio_total) order by ti.nombre, ti.id), '[]'::jsonb)
                           from public.ticket_item ti where ti.ticket_id = x.id)
             ) order by x.creado_el desc), '[]'::jsonb))
    into v_res
    from (select t.id, t.creado_el, t.monto_total, t.meses_sin_intereses, t.url_imagen, s.nombre as sucursal, coalesce(zs.nombre, zv.nombre) as zona, pv.nombre as vendedora
            from public.tickets t
            left join public.sucursales s on s.id = t.sucursal_id left join public.zonas zs on zs.id = s.zona_id
            left join public.promovendedoras pv on pv.id = t.promovendedora_id left join public.zonas zv on zv.id = pv.zona_id
           where t.cliente_id = p_id order by t.creado_el desc limit 300) x;
  return jsonb_build_object('ok', true) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.cliente_compras(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.cliente_compras(p_actor uuid, p_id bigint) to service_role;
