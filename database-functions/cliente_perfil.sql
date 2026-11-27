set check_function_bodies = false;

-- public.cliente_perfil(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.cliente_perfil(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  c record;
  v_tz constant text := 'America/Mexico_City';
  v_ventas boolean;
  v_fotos boolean;
  v_prom boolean;
  v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select cl.id, cl.nombre, cl.telefono, cl.correo, cl.codigo_postal, cl.colonia, cl.nombre_ticket, cl.creado_el, cl.promovendedora_registro_id as pid,
         p.nombre as promo, p.zona_id as promo_zona_id, z.nombre as promo_zona
    into c
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
   where cl.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (c.promo_zona_id is null or not (c.promo_zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  v_ventas := 'ventas.ver' = any (a.permisos);
  v_fotos := 'clientes.fotos' = any (a.permisos);
  v_prom := 'promovendedoras.ver' = any (a.permisos);

  with tk as (
         select t.id, t.creado_el, (t.creado_el at time zone v_tz)::date as dia, (t.creado_el at time zone v_tz)::time as hora,
                t.monto_total, nullif(btrim(t.meses_sin_intereses), '') as msi, t.sucursal_id, t.promovendedora_id, t.url_imagen,
                s.nombre as sucursal, s.cadena,
                coalesce(s.zona_id, pv.zona_id) as zona_id, coalesce(zs.nombre, zv.nombre) as zona,
                pv.nombre as vendedora
           from public.tickets t
           left join public.sucursales s on s.id = t.sucursal_id
           left join public.zonas zs on zs.id = s.zona_id
           left join public.promovendedoras pv on pv.id = t.promovendedora_id
           left join public.zonas zv on zv.id = pv.zona_id
          where t.cliente_id = p_id),
       it0 as (
         select ti.ticket_id, ti.nombre, ti.sku, ti.cantidad, ti.precio_total, coalesce(ti.descuento_liverpool, 0) as descuento,
                coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar') as marca,
                lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons' as es_seasons,
                public._clave_producto(ti.sku, ti.nombre) as clave,
                case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end as precio
           from public.ticket_item ti where ti.ticket_id in (select id from tk)),
       it as (select * from it0),
       pz as (select ticket_id, sum(cantidad) as piezas from it group by ticket_id),
       tp as (select k.*, coalesce(pz.piezas, 0) as piezas from tk k left join pz on pz.ticket_id = k.id)
  select jsonb_build_object(
    'resumen', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(monto_total), 0), 'piezas', coalesce(sum(piezas), 0),
                                          'primera', min(dia), 'ultima', max(dia), 'conMsi', count(*) filter (where msi ~ '[1-9]')) from tp),
    'zonas', (select coalesce(jsonb_agg(jsonb_build_object('zonaId', zid, 'zona', zn, 'tickets', n, 'monto', m) order by n desc, m desc, zn), '[]'::jsonb)
                from (select zona_id as zid, coalesce(zona, 'Sin zona') as zn, count(*) as n, sum(monto_total) as m from tp group by 1, 2) q),
    'sucursales', (select coalesce(jsonb_agg(jsonb_build_object('sucursalId', sid, 'sucursal', sn, 'cadena', cad, 'zona', zn, 'tickets', n, 'monto', m, 'ultima', u) order by n desc, m desc, u desc), '[]'::jsonb)
                     from (select sucursal_id as sid, coalesce(sucursal, 'Sin sucursal') as sn, max(cadena) as cad, max(zona) as zn, count(*) as n, sum(monto_total) as m, max(dia) as u from tp group by 1, 2) q),
    'vendedoras', (select coalesce(jsonb_agg(jsonb_build_object('id', case when v_prom then pid end, 'nombre', nm, 'zona', zn, 'tickets', n, 'monto', m, 'esRegistro', pid = c.pid) order by (pid = c.pid) desc, n desc, m desc, nm), '[]'::jsonb)
                     from (select tp.promovendedora_id as pid, coalesce(max(vendedora), 'Desconocida') as nm, max(zv.nombre) as zn, count(*) as n, sum(monto_total) as m
                             from tp left join public.promovendedoras pv2 on pv2.id = tp.promovendedora_id left join public.zonas zv on zv.id = pv2.zona_id group by tp.promovendedora_id) q),
    'productos', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'sku', sku, 'marca', marca, 'piezas', z, 'monto', m, 'compras', n, 'ultima', u) order by m desc, z desc, nombre), '[]'::jsonb)
                    from (select min(i.nombre) as nombre, max(i.sku) as sku, min(i.marca) as marca, sum(i.cantidad) as z, sum(i.precio_total) as m, count(distinct i.ticket_id) as n, max(k.dia) as u
                            from it i join tk k on k.id = i.ticket_id group by i.clave order by sum(i.precio_total) desc, sum(i.cantidad) desc, min(i.nombre) limit 100) q),
    'marcas', (select coalesce(jsonb_agg(jsonb_build_object('marca', marca, 'piezas', z, 'monto', m) order by m desc), '[]'::jsonb)
                 from (select marca, sum(cantidad) as z, sum(precio_total) as m from it group by 1) q),
    'descuentos', (select jsonb_build_object('conDescuento', count(*) filter (where descuento > 0), 'articulos', count(*)) from it),
    'planes', (select coalesce(jsonb_agg(jsonb_build_object('valor', msi, 'tickets', n) order by n desc, msi), '[]'::jsonb)
                 from (select msi, count(*) as n from tp where msi is not null group by 1) q),
    'meses', (select coalesce(jsonb_agg(jsonb_build_object('mes', mes, 'tickets', n, 'monto', m) order by mes), '[]'::jsonb)
                from (select to_char(dia, 'YYYY-MM') as mes, count(*) as n, sum(monto_total) as m from tp group by 1) q),
    'ticketsTotal', (select count(*) from tp),
    'tickets', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', x.id, 'fecha', x.dia, 'hora', left(x.hora::text, 5), 'monto', x.monto_total, 'piezas', x.piezas, 'sucursal', x.sucursal, 'zona', x.zona,
                  'vendedora', x.vendedora, 'plan', x.msi, 'urlImagen', case when v_fotos then x.url_imagen end,
                  'items', (select coalesce(jsonb_agg(jsonb_build_object('nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precioTotal', i.precio_total, 'marca', i.marca,
                                                                           'esSeasons', i.es_seasons)
                                                  order by i.nombre), '[]'::jsonb) from it i where i.ticket_id = x.id)
                ) order by x.creado_el desc), '[]'::jsonb) from (select * from tp order by creado_el desc limit 100) x)
  ) into v_res;

  return jsonb_build_object('ok', true,
    'cliente', jsonb_build_object('id', c.id, 'nombre', c.nombre, 'telefono', c.telefono, 'correo', c.correo, 'codigoPostal', c.codigo_postal, 'colonia', c.colonia,
                                  'nombreTicket', c.nombre_ticket, 'registro', (c.creado_el at time zone v_tz)::date,
                                  'registradaPor', jsonb_build_object('id', case when v_prom then c.pid end, 'nombre', c.promo, 'zonaId', c.promo_zona_id, 'zona', c.promo_zona)),
    'permisos', jsonb_build_object('ventas', v_ventas, 'promovendedoras', v_prom, 'fotos', v_fotos)) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.cliente_perfil(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.cliente_perfil(p_actor uuid, p_id bigint) to service_role;
