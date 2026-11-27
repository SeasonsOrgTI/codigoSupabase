set check_function_bodies = false;

-- public._productos_resumen(p_cliente bigint)
CREATE OR REPLACE FUNCTION public._productos_resumen(p_cliente bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('productos', coalesce(jsonb_agg(jsonb_build_object('nombre', b.nombre, 'piezas', b.piezas) order by b.rn) filter (where b.rn <= 3), '[]'::jsonb), 'total', coalesce(max(b.rn), 0))
    from (select a.nombre, a.piezas, row_number() over (order by a.ultima desc, a.nombre) as rn
            from (select (array_agg(ti.nombre order by t.creado_el desc))[1] as nombre, sum(ti.cantidad) as piezas, max(t.creado_el) as ultima
                    from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
                   where t.cliente_id = p_cliente group by lower(regexp_replace(btrim(ti.nombre), '\s+', ' ', 'g'))) a) b;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._productos_resumen(p_cliente bigint) from public, anon, authenticated, service_role;
grant execute on function public._productos_resumen(p_cliente bigint) to service_role;
