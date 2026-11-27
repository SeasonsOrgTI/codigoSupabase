set check_function_bodies = false;

-- public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer)
CREATE OR REPLACE FUNCTION public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  v_perm   text;
  v_lim    integer := least(greatest(coalesce(p_limite, 50), 1), 100);
  v_off    integer := greatest(coalesce(p_desplazamiento, 0), 0);
  -- el texto se busca tal cual: se escapan los comodines de LIKE
  v_q      text := case when nullif(btrim(coalesce(p_texto, '')), '') is null then null
                        else '%' || replace(replace(replace(lower(btrim(p_texto)), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  v_total  bigint;
  v_filas  jsonb;
begin
  v_perm := case p_tipo when 'accesos' then 'bitacora.accesos' when 'reclasificaciones' then 'bitacora.reclasificaciones' when 'metas' then 'bitacora.metas'
                  when 'exportaciones' then 'bitacora.exportaciones' when 'segmentos' then 'bitacora.segmentos' end;
  if v_perm is null then return jsonb_build_object('ok', false, 'error', 'tipo_invalido'); end if;

  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not (v_perm = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'requiere_todas_las_zonas'); end if;

  if p_tipo in ('accesos', 'exportaciones', 'segmentos') then
    select count(*) into v_total from public.bitacora_accesos b
     where (case p_tipo when 'exportaciones' then b.accion = 'clientes_exportados' when 'segmentos' then b.accion like 'segmento\_%'
                       else b.accion <> 'clientes_exportados' and b.accion not like 'segmento\_%' end)
       and (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', b.actor_nombre, b.actor_email, b.accion, b.objetivo_nombre, b.detalle::text)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.creado_el as fecha, b.actor_nombre as persona, b.actor_email as correo, b.accion, b.objetivo_tipo as "objetivoTipo", b.objetivo_nombre as "objetivoNombre", b.detalle
        from public.bitacora_accesos b
       where (case p_tipo when 'exportaciones' then b.accion = 'clientes_exportados' when 'segmentos' then b.accion like 'segmento\_%'
                       else b.accion <> 'clientes_exportados' and b.accion not like 'segmento\_%' end)
         and (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', b.actor_nombre, b.actor_email, b.accion, b.objetivo_nombre, b.detalle::text)) like v_q)
       order by b.creado_el desc, b.id desc limit v_lim offset v_off) r;

  elsif p_tipo = 'reclasificaciones' then
    select count(*) into v_total from public.ticket_item_bitacora b
     where (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', b.nombre_item, b.sku, b.ticket_id::text, b.tipo_cambio, b.usuario_nombre, b.usuario_email, b.usuario_rol)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.creado_el as fecha, b.ticket_id as "ticketId", b.ticket_item_id as "articuloId", b.nombre_item as articulo, b.sku, b.tipo_cambio as "tipoCambio",
             b.valor_anterior as anterior, b.valor_nuevo as nuevo, b.usuario_nombre as persona, b.usuario_email as correo, b.usuario_rol as rol
        from public.ticket_item_bitacora b
       where (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', b.nombre_item, b.sku, b.ticket_id::text, b.tipo_cambio, b.usuario_nombre, b.usuario_email, b.usuario_rol)) like v_q)
       order by b.creado_el desc, b.id desc limit v_lim offset v_off) r;

  else
    select count(*) into v_total from public.metas_bitacora b
      left join public.perfiles p on p.id = b.usuario_id left join public.promovendedoras pr on pr.id = b.promovendedora_id
     where (p_desde is null or (b.fecha_hora at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.fecha_hora at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', p.nombre, p.email, b.rol, b.accion, b.tipo_meta, pr.nombre, b.promovendedora_id, b.periodo, b.nivel, b.detalle, b.origen)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.fecha_hora as fecha, coalesce(nullif(btrim(p.nombre), ''), p.email::text) as persona, p.email::text as correo, b.rol, b.accion, b.tipo_meta as "tipoMeta",
             pr.nombre as promovendedora, b.promovendedora_id as "promovendedoraId", b.periodo, b.nivel, b.clave, b.valor_anterior as anterior, b.valor_nuevo as nuevo, b.detalle, b.origen
        from public.metas_bitacora b
        left join public.perfiles p on p.id = b.usuario_id left join public.promovendedoras pr on pr.id = b.promovendedora_id
       where (p_desde is null or (b.fecha_hora at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.fecha_hora at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', p.nombre, p.email, b.rol, b.accion, b.tipo_meta, pr.nombre, b.promovendedora_id, b.periodo, b.nivel, b.detalle, b.origen)) like v_q)
       order by b.fecha_hora desc, b.id desc limit v_lim offset v_off) r;
  end if;

  return jsonb_build_object('ok', true, 'total', v_total, 'filas', v_filas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer) from public, anon, authenticated, service_role;
grant execute on function public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer) to service_role;
