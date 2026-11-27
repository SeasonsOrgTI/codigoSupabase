set check_function_bodies = false;

-- public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean)
CREATE OR REPLACE FUNCTION public.ventas_listar(p_actor uuid, p_filtros jsonb DEFAULT '{}'::jsonb, p_orden text DEFAULT 'fecha'::text, p_dir text DEFAULT 'desc'::text, p_desde integer DEFAULT 0, p_limite integer DEFAULT 25, p_resumen boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; v_col text; v_dir text;
  v_zona text; v_suc text; v_clas text; v_q text; v_fdesde date; v_fhasta date; v_patron text;
  v_filtrado text; v_resumen jsonb; v_filas jsonb; v_col_p text;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('ventas.ver' = any (a.permisos)) or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  v_col := case p_orden when 'fecha' then 'f.creado_el' when 'zona' then 'f.zona' when 'vendedor' then 'f.vendedor' when 'piezas' then 'f.piezas' when 'total' then 'f.monto_total' end;
  v_dir := lower(coalesce(p_dir, ''));
  v_col_p := replace(v_col, 'f.', 'p.');
  if v_col is null or v_dir not in ('asc', 'desc') or p_desde is null or p_desde < 0 or p_limite is null or p_limite < 1 or p_limite > 500 then
    return jsonb_build_object('ok', false, 'error', 'parametros_invalidos');
  end if;

  begin
    v_zona := nullif(p_filtros ->> 'zona', '');
    v_suc  := nullif(p_filtros ->> 'sucursal', '');
    v_clas := nullif(p_filtros ->> 'clasificacion', '');
    v_q    := nullif(btrim(left(coalesce(p_filtros ->> 'q', ''), 100)), '');
    v_fdesde := nullif(p_filtros ->> 'desde', '')::date;
    v_fhasta := nullif(p_filtros ->> 'hasta', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'error', 'filtros_invalidos');
  end;
  if v_clas is not null and v_clas not in ('sin_clasificar', 'con_externos', 'manual') then
    return jsonb_build_object('ok', false, 'error', 'filtros_invalidos');
  end if;
  -- la búsqueda es un texto, no un patrón: los comodines de LIKE se escapan
  v_patron := case when v_q is null then null else '%' || replace(replace(replace(lower(v_q), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;

  -- Los filtros se escriben una sola vez. El encabezado (total y resumen) y la página son dos consultas distintas: así, al cambiar de página, la base solo recorre las filas
  -- que necesita (con el índice de fecha) en lugar de calcular todo el historial filtrado.
  v_filtrado := $q$(
      select f.* from public._ventas_base($1, $2) f
       where ($3::text is null or f.zona = $3)
         and ($4::text is null or f.sucursales = $4)
         and ($5::date is null or (f.creado_el at time zone 'America/Mexico_City')::date >= $5)
         and ($6::date is null or (f.creado_el at time zone 'America/Mexico_City')::date <= $6)
         and ($7::text is null or case $7
               when 'sin_clasificar' then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and (i.marca_tipo is null or i.marca_tipo = ''))
               when 'con_externos'   then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and i.marca_tipo is not null and i.marca_tipo <> '' and lower(btrim(i.marca_tipo)) <> 'seasons')
               when 'manual'         then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and i.clasificacion_manual)
             end)
         and ($8::text is null or lower(concat_ws(' ', f.id::text, f.vendedor, f.zona, f.sucursales, f.cliente, f.meses_sin_intereses,
               to_char(f.creado_el at time zone 'America/Mexico_City', 'DD/MM/YY'), f.monto_total::text, f.piezas::text)) like $8 escape '\')
    )$q$;

  if coalesce(p_resumen, true) then
    execute format($q$
      select jsonb_build_object(
        'total', count(*), 'piezas', coalesce(sum(piezas), 0),
        'conValor', count(*) filter (where monto_total > 0), 'sumaConValor', coalesce(sum(monto_total) filter (where monto_total > 0), 0),
        'promovendedoras', count(distinct vendedor) filter (where vendedor <> 'Desconocido'),
        'sucursales', count(distinct sucursales) filter (where sucursales <> 'Sin sucursal asignada'),
        'conCliente', count(*) filter (where c_nombre is not null and c_nombre <> ''),
        'conFoto', count(*) filter (where coalesce(url_imagen, '') <> ''))
      from %1$s f $q$, v_filtrado)
    into v_resumen using a.todas, a.zonas, v_zona, v_suc, v_fdesde, v_fhasta, v_clas, v_patron;
  end if;

  execute format($q$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'monto_total', p.monto_total, 'url_imagen', p.url_imagen, 'creado_el', p.creado_el, 'meses_sin_intereses', p.meses_sin_intereses, 'promovendedora_id', p.promovendedora_id,
        'ticket_item', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precio_unitario', i.precio_unitario,
            'precio_total', i.precio_total, 'marca_tipo', i.marca_tipo, 'descuento_liverpool', i.descuento_liverpool, 'precio_sin_descuento', i.precio_sin_descuento,
            'clasificado', i.clasificado, 'clasificacion_manual', i.clasificacion_manual) order by i.id) from public.ticket_item i where i.ticket_id = p.id), '[]'::jsonb),
        'clientes', case when p.c_id is null then null else jsonb_build_object('nombre', p.c_nombre) end,
        'sucursal_1', case when p.s1_id is null then null else jsonb_build_object('id', p.s1_id, 'nombre', p.s1_nombre, 'zonas', case when p.z1_id is null then null else jsonb_build_object('id', p.z1_id, 'nombre', p.z1_nombre) end) end,
        'sucursal_2', case when p.s2_id is null then null else jsonb_build_object('id', p.s2_id, 'nombre', p.s2_nombre) end,
        'promovendedoras', case when p.p_id is null then null else jsonb_build_object('nombre', p.p_nombre, 'zonas', case when p.zp_id is null then null else jsonb_build_object('id', p.zp_id, 'nombre', p.zp_nombre) end) end
      ) order by %3$s %2$s, p.id desc), '[]'::jsonb)
    from (select f.* from %4$s f order by %1$s %2$s, f.id desc offset $9 limit $10) p $q$, v_col, v_dir, v_col_p, v_filtrado)
  into v_filas using a.todas, a.zonas, v_zona, v_suc, v_fdesde, v_fhasta, v_clas, v_patron, p_desde, p_limite;

  return jsonb_build_object('ok', true, 'total', (v_resumen ->> 'total')::bigint, 'resumen', v_resumen, 'filas', v_filas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean) from public, anon, authenticated, service_role;
grant execute on function public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean) to service_role;
