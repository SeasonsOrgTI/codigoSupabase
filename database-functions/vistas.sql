-- ============================================================================
-- VISTAS · base de datos de producción · exportadas de Supabase el 27 de noviembre de 2026 · 2 vistas
-- Se pueden correr varias veces (create or replace view). Requieren que existan antes las tablas que usan (public.sellout_liverpool, public.sucursales,
-- public.auditoria_kapso_mensajes y public.mensajes_crudos). Los nombres de tablas van con su esquema completo.
-- ============================================================================

-- dashboard_pdv_sellout_dia
-- Sell-out de Liverpool por sucursal y día, SIN IVA (el dashboard lo multiplica por 1.16). Enlaza cada fila de sellout_liverpool con su sucursal por el NOMBRE (sucursales.nombre_sellout contra sellout_liverpool.tienda, sin distinguir mayúsculas ni espacios en los extremos): lo que no se enlaza se descarta. La fecha sale de anio, mes y dia; si faltan, del texto de fecha (DD/MM/AA).
create or replace view public.dashboard_pdv_sellout_dia as
 SELECT sucursal_id,
    fecha,
    sum(venta_bruta) AS venta_bruta,
    sum(piezas) AS piezas
   FROM ( SELECT s.id AS sucursal_id,
            COALESCE(make_date(l.anio::integer, l.mes::integer, l.dia::integer), to_date(l.fecha, 'DD/MM/YY'::text)) AS fecha,
            COALESCE(l.venta_bruta, 0::numeric) AS venta_bruta,
            COALESCE(l.piezas, 0) AS piezas
           FROM public.sellout_liverpool l
             JOIN public.sucursales s ON upper(btrim(s.nombre_sellout)) = upper(btrim(l.tienda))) t
  WHERE fecha IS NOT NULL
  GROUP BY sucursal_id, fecha;

-- v_conciliacion_mensajes
-- Cruza cada mensaje ENTRANTE de auditoria_kapso_mensajes con su fila en la cola (mensajes_crudos): mismo teléfono (últimos 10 dígitos) y menos de 60 segundos de diferencia. crudo_id vacío = el mensaje llegó de WhatsApp y nunca entró a la cola.
create or replace view public.v_conciliacion_mensajes as
 WITH match_unico_por_crudo AS (
         SELECT k_1.wamid,
            c.id AS crudo_id,
            c.status AS estatus_procesamiento,
            c.created_at AS fecha_supabase,
            row_number() OVER (PARTITION BY c.id ORDER BY (abs(EXTRACT(epoch FROM c.created_at) - k_1."timestamp"::numeric))) AS rn
           FROM public.auditoria_kapso_mensajes k_1
             JOIN public.mensajes_crudos c ON "right"(k_1.sender::text, 10) = c.telefono_promovendedora::text AND abs(EXTRACT(epoch FROM c.created_at) - k_1."timestamp"::numeric) < 60::numeric
          WHERE k_1.direccion::text = 'inbound'::text
        )
 SELECT k.wamid,
    k.sender AS telefono,
    to_timestamp(k."timestamp"::double precision) AS fecha_kapso,
    k.contenido AS contenido_kapso,
    k.tiene_media,
    m.crudo_id,
    m.estatus_procesamiento,
    m.fecha_supabase
   FROM public.auditoria_kapso_mensajes k
     LEFT JOIN ( SELECT match_unico_por_crudo.wamid,
            match_unico_por_crudo.crudo_id,
            match_unico_por_crudo.estatus_procesamiento,
            match_unico_por_crudo.fecha_supabase,
            match_unico_por_crudo.rn
           FROM match_unico_por_crudo
          WHERE match_unico_por_crudo.rn = 1) m ON k.wamid::text = m.wamid::text
  WHERE k.direccion::text = 'inbound'::text
  ORDER BY k."timestamp" DESC;
