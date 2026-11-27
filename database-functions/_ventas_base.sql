set check_function_bodies = false;

-- public._ventas_base(p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._ventas_base(p_todas boolean, p_zonas bigint[])
 RETURNS TABLE(id bigint, creado_el timestamp with time zone, monto_total numeric, url_imagen text, meses_sin_intereses character varying, promovendedora_id character varying, c_id bigint, c_nombre character varying, p_id character varying, p_nombre character varying, zp_id bigint, zp_nombre character varying, s1_id bigint, s1_nombre character varying, z1_id bigint, z1_nombre character varying, s2_id bigint, s2_nombre character varying, zona text, vendedor text, sucursales text, cliente text, piezas integer)
 LANGUAGE sql
 STABLE
AS $function$
  select t.id, t.creado_el, t.monto_total, t.url_imagen, t.meses_sin_intereses, t.promovendedora_id,
         c.id, c.nombre, p.id, p.nombre, zp.id, zp.nombre,
         s1.id, s1.nombre, z1.id, z1.nombre, s2.id, s2.nombre,
         coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada'),
         coalesce(nullif(p.nombre, ''), nullif(t.promovendedora_id, ''), 'Desconocido'),
         case when nullif(s1.nombre, '') is not null and nullif(s2.nombre, '') is not null then s1.nombre || ' / ' || s2.nombre
              when nullif(s1.nombre, '') is not null then s1.nombre
              when nullif(s2.nombre, '') is not null then s2.nombre
              else 'Sin sucursal asignada' end,
         coalesce(nullif(c.nombre, ''), 'General / Desconocido'),
         coalesce(it.piezas, 0)
    from public.tickets t
    left join public.promovendedoras p on p.id = t.promovendedora_id
    left join public.sucursales s1 on s1.id = t.sucursal_id
    left join public.sucursales s2 on s2.id = t.sucursal_secundaria_id
    left join public.clientes c on c.id = t.cliente_id
    left join public.zonas z1 on z1.id = s1.zona_id
    left join public.zonas zp on zp.id = p.zona_id
    left join lateral (select sum(i.cantidad)::integer as piezas from public.ticket_item i where i.ticket_id = t.id) it on true
   where p_todas or s1.zona_id = any (p_zonas) or p.zona_id = any (p_zonas);
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._ventas_base(p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._ventas_base(p_todas boolean, p_zonas bigint[]) to service_role;
