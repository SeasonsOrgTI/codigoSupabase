set check_function_bodies = false;

-- public._clientes_base(p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._clientes_base(p_todas boolean, p_zonas bigint[])
 RETURNS TABLE(id bigint, nombre text, telefono text, correo text, codigo_postal text, colonia text, colonia_n text, creado_el timestamp with time zone, registro_dia date, zona_id bigint, zona text, promo text, compras bigint, monto numeric, ticket_promedio numeric, primera date, ultima date, sucursal_ids bigint[], cadenas_n text[], sucursal_fav text, n_seasons bigint, n_externos bigint, con_msi boolean, con_desc boolean, correo_valido boolean, tiene_tel boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select cl.id, cl.nombre::text, cl.telefono::text, cl.correo::text, cl.codigo_postal::text, cl.colonia::text, nullif(lower(btrim(cl.colonia)), ''), cl.creado_el,
         (cl.creado_el at time zone 'America/Mexico_City')::date, p.zona_id, z.nombre::text, p.nombre::text,
         coalesce(m.compras, 0), coalesce(m.monto, 0), case when m.compras > 0 then round(m.monto / m.compras, 2) end, m.primera, m.ultima,
         coalesce(m.sucs, '{}'::bigint[]), coalesce(m.cadenas, '{}'::text[]), f.nombre::text,
         coalesce(it.n_s, 0), coalesce(it.n_e, 0), coalesce(m.con_msi, false), coalesce(it.con_desc, false),
         public._correo_valido(cl.correo), coalesce(cl.telefono ~ '[0-9]', false)
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
    left join (
      select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto,
             min((t.creado_el at time zone 'America/Mexico_City')::date) as primera, max((t.creado_el at time zone 'America/Mexico_City')::date) as ultima,
             array_agg(distinct t.sucursal_id) filter (where t.sucursal_id is not null) as sucs,
             array_agg(distinct lower(btrim(s.cadena))) filter (where nullif(btrim(s.cadena), '') is not null) as cadenas,
             bool_or(nullif(btrim(t.meses_sin_intereses), '') ~ '[1-9]') as con_msi
        from public.tickets t left join public.sucursales s on s.id = t.sucursal_id
       where t.cliente_id is not null group by t.cliente_id
    ) m on m.cliente_id = cl.id
    left join (
      select distinct on (q.cliente_id) q.cliente_id, q.nombre
        from (select t.cliente_id, s.nombre, count(*) as n, sum(t.monto_total) as mt
                from public.tickets t join public.sucursales s on s.id = t.sucursal_id
               where t.cliente_id is not null group by t.cliente_id, s.id, s.nombre) q
       order by q.cliente_id, q.n desc, q.mt desc, q.nombre
    ) f on f.cliente_id = cl.id
    left join (
      select t.cliente_id,
             count(*) filter (where lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons') as n_s,
             count(*) filter (where nullif(btrim(ti.marca_tipo), '') is not null and lower(btrim(ti.marca_tipo)) <> 'seasons') as n_e,
             bool_or(coalesce(ti.descuento_liverpool, 0) > 0) as con_desc
        from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
       where t.cliente_id is not null group by t.cliente_id
    ) it on it.cliente_id = cl.id
   where p_todas or (p.zona_id is not null and p.zona_id = any (p_zonas));
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._clientes_base(p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._clientes_base(p_todas boolean, p_zonas bigint[]) to service_role;
