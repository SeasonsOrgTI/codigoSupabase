set check_function_bodies = false;

-- public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date)
CREATE OR REPLACE FUNCTION public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record;
  v_tz constant text := 'America/Mexico_City';
  v_dias integer; v_pd date; v_ph date;
  v_ini timestamptz; v_fin timestamptz; v_ini_p timestamptz; v_fin_p timestamptz;
  v_prev jsonb; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) or not ('ventas.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into p from public.promovendedoras where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 365 then return jsonb_build_object('ok', false, 'error', 'rango_invalido'); end if;

  v_dias := p_hasta - p_desde + 1; v_pd := p_desde - v_dias; v_ph := p_desde - 1;
  v_ini := p_desde::timestamp at time zone v_tz;  v_fin := (p_hasta + 1)::timestamp at time zone v_tz;
  v_ini_p := v_pd::timestamp at time zone v_tz;   v_fin_p := p_desde::timestamp at time zone v_tz;

  select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(t.monto_total), 0),
                            'piezas', coalesce(sum((select sum(ti.cantidad) from public.ticket_item ti where ti.ticket_id = t.id)), 0))
    into v_prev from public.tickets t where t.promovendedora_id = p_id and t.creado_el >= v_ini_p and t.creado_el < v_fin_p;

  with tk0 as (
         select t.id, t.creado_el, (t.creado_el at time zone v_tz)::date as dia, (t.creado_el at time zone v_tz)::time as hora,
                t.monto_total, t.sucursal_id, t.url_imagen, s.nombre as sucursal
           from public.tickets t left join public.sucursales s on s.id = t.sucursal_id
          where t.promovendedora_id = p_id and t.creado_el >= v_ini and t.creado_el < v_fin),
       it as (
         select ti.ticket_id, ti.nombre, ti.sku, ti.cantidad, ti.precio_total, coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar') as marca
           from public.ticket_item ti where ti.ticket_id in (select id from tk0)),
       pz as (select ticket_id, sum(cantidad) as piezas from it group by ticket_id),
       tk as (
         select k.*, coalesce(pz.piezas, 0) as piezas,
                case
                  when k.sucursal_id is null then 'sin_sucursal'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id = k.sucursal_id and k.hora between v.hora_inicio and v.hora_fin) then 'en_visita'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id <> k.sucursal_id and k.hora between v.hora_inicio and v.hora_fin) then 'otra_sucursal'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id = k.sucursal_id) then 'horario_distinto'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia) then 'otra_sucursal'
                  else 'sin_visita' end as categoria
           from tk0 k left join pz on pz.ticket_id = k.id)
  select jsonb_build_object(
    'actual', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(monto_total), 0), 'piezas', coalesce(sum(piezas), 0)) from tk),
    'serie', (select coalesce(jsonb_agg(jsonb_build_object('fecha', d::date, 'tickets', coalesce(x.n, 0), 'monto', coalesce(x.m, 0), 'piezas', coalesce(x.z, 0)) order by d), '[]'::jsonb)
                from generate_series(p_desde, p_hasta, interval '1 day') d
                left join (select dia, count(*) as n, sum(monto_total) as m, sum(piezas) as z from tk group by dia) x on x.dia = d::date),
    'porHora', (select coalesce(jsonb_agg(jsonb_build_object('hora', h, 'tickets', n, 'monto', m) order by h), '[]'::jsonb)
                  from (select extract(hour from hora)::int as h, count(*) as n, sum(monto_total) as m from tk group by 1) q),
    'porDiaSemana', (select coalesce(jsonb_agg(jsonb_build_object('dia', d, 'tickets', n, 'monto', m) order by d), '[]'::jsonb)
                       from (select extract(isodow from dia)::int as d, count(*) as n, sum(monto_total) as m from tk group by 1) q),
    'porSucursal', (select coalesce(jsonb_agg(jsonb_build_object('sucursalId', sid, 'sucursal', nom, 'tickets', n, 'monto', m, 'piezas', z) order by m desc, nom), '[]'::jsonb)
                      from (select sucursal_id as sid, coalesce(sucursal, 'Sin sucursal') as nom, count(*) as n, sum(monto_total) as m, sum(piezas) as z from tk group by 1, 2) q),
    'porMarca', (select coalesce(jsonb_agg(jsonb_build_object('marca', marca, 'piezas', z, 'monto', m) order by m desc), '[]'::jsonb)
                   from (select marca, sum(cantidad) as z, sum(precio_total) as m from it group by 1) q),
    'topProductos', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'sku', sku, 'marca', marca, 'piezas', z, 'monto', m) order by z desc, m desc, nombre), '[]'::jsonb)
                       from (select nombre, max(sku) as sku, min(marca) as marca, sum(cantidad) as z, sum(precio_total) as m from it group by nombre order by sum(cantidad) desc, sum(precio_total) desc, nombre limit 10) q),
    'categorias', (select jsonb_build_object(
        'en_visita',        jsonb_build_object('tickets', count(*) filter (where categoria = 'en_visita'),        'monto', coalesce(sum(monto_total) filter (where categoria = 'en_visita'), 0)),
        'otra_sucursal',    jsonb_build_object('tickets', count(*) filter (where categoria = 'otra_sucursal'),    'monto', coalesce(sum(monto_total) filter (where categoria = 'otra_sucursal'), 0)),
        'horario_distinto', jsonb_build_object('tickets', count(*) filter (where categoria = 'horario_distinto'), 'monto', coalesce(sum(monto_total) filter (where categoria = 'horario_distinto'), 0)),
        'sin_visita',       jsonb_build_object('tickets', count(*) filter (where categoria = 'sin_visita'),       'monto', coalesce(sum(monto_total) filter (where categoria = 'sin_visita'), 0)),
        'sin_sucursal',     jsonb_build_object('tickets', count(*) filter (where categoria = 'sin_sucursal'),     'monto', coalesce(sum(monto_total) filter (where categoria = 'sin_sucursal'), 0))) from tk),
    'visitas', (select jsonb_build_object('programadas', count(*),
                  'conVenta', count(*) filter (where exists (select 1 from tk where tk.dia = v.fecha and tk.sucursal_id = v.sucursal_id and tk.hora between v.hora_inicio and v.hora_fin)))
                  from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha between p_desde and p_hasta),
    'ticketsTotal', (select count(*) from tk),
    'tickets', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', x.id, 'fecha', x.dia, 'hora', left(x.hora::text, 5), 'monto', x.monto_total, 'piezas', x.piezas, 'sucursalId', x.sucursal_id, 'sucursal', x.sucursal,
                  'categoria', x.categoria, 'urlImagen', x.url_imagen,
                  'items', (select coalesce(jsonb_agg(jsonb_build_object('nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precioTotal', i.precio_total, 'marca', i.marca) order by i.nombre), '[]'::jsonb) from it i where i.ticket_id = x.id),
                  'visitasDelDia', (select coalesce(jsonb_agg(jsonb_build_object('sucursal', s2.nombre, 'desde', left(v.hora_inicio::text, 5), 'hasta', left(v.hora_fin::text, 5)) order by v.hora_inicio), '[]'::jsonb)
                                      from public.promovendedora_visitas v join public.sucursales s2 on s2.id = v.sucursal_id where v.promovendedora_id = p_id and v.fecha = x.dia)
                ) order by x.creado_el desc), '[]'::jsonb) from (select * from tk order by creado_el desc limit 300) x)
  ) into v_res;

  return jsonb_build_object('ok', true,
    'promovendedora', jsonb_build_object('id', p.id, 'nombre', p.nombre),
    'periodo', jsonb_build_object('desde', p_desde, 'hasta', p_hasta, 'dias', v_dias, 'previoDesde', v_pd, 'previoHasta', v_ph),
    'previo', v_prev) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date) to service_role;
