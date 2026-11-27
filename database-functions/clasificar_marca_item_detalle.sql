set check_function_bodies = false;

-- public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
CREATE OR REPLACE FUNCTION public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
 RETURNS TABLE(marca text, regla text)
 LANGUAGE plpgsql
AS $function$
declare
  c_sku_min constant integer := 6;  -- los SKU de menos caracteres no se buscan dentro del nombre
  v_manual  text;
begin
  -- ESCALÓN 0 (NUEVO · CORRECCIONES MANUALES MANDAN): mismo nombre y precio que un artículo corregido a mano.
  --   Si hay varias correcciones distintas, gana la más reciente. Solo cuentan los corregidos a mano, no los
  --   heredados, así que una corrección no se propaga en cadena.
  if p_precio_sin_descuento > 0 and btrim(coalesce(p_nombre, '')) <> '' then
    select ti.marca_tipo into v_manual
      from public.ticket_item ti
      left join lateral (
        select max(b.creado_el) as cuando from public.ticket_item_bitacora b where b.ticket_item_id = ti.id
      ) b on true
     where ti.clasificacion_manual = true
       and lower(btrim(coalesce(ti.marca_tipo, ''))) in ('seasons', 'externa')
       and ti.id <> coalesce(p_item_id, -1)
       and abs(ti.precio_sin_descuento - p_precio_sin_descuento) <= 1.00
       and public.nombres_equivalentes(ti.nombre, p_nombre)
     order by b.cuando desc nulls last, ti.id desc
     limit 1;

    if v_manual is not null then
      return query select case when lower(btrim(v_manual)) = 'seasons' then 'Seasons' else 'Externa' end, 'heredado_manual'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 1: los registros "Solo Texto" solo traen productos Seasons
  if p_origen = 'Solo Texto' then
    return query select 'Seasons'::text, 'texto'::text;
    return;
  end if;

  -- ESCALÓN 2: marcas externas conocidas
  if p_nombre ilike any (array['%ISDIN%', '%VICHY%', '%LA ROCHE%', '%CERAVE%', '%EUCERIN%', '%SKIN1004%', '%DR ALTHEA%', '%NIVEA%']) then
    return query select 'Externa'::text, 'marca_externa'::text;
    return;
  end if;

  -- ESCALÓN 3: el nombre dice SEASONS
  if p_nombre ilike '%SEASONS%' then
    return query select 'Seasons'::text, 'nombre_seasons'::text;
    return;
  end if;

  -- ESCALÓN 4: el SKU está en el catálogo maestro (un SKU vacío no cuenta)
  if p_sku is not null and btrim(p_sku) <> '' then
    if exists (select 1 from public.catalogo_maestro where sku = p_sku) then
      return query select 'Seasons'::text, 'sku_catalogo_maestro'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 5: el SKU está en el catálogo de Liverpool (un SKU vacío no cuenta)
  if p_sku is not null and btrim(p_sku) <> '' then
    if exists (select 1 from public.catalogo_liverpool where sku = p_sku) then
      return query select 'Seasons'::text, 'sku_catalogo_liverpool'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 5b: el nombre contiene el SKU de un producto del catálogo maestro (solo SKU de 6 o más caracteres;
  --   strpos en lugar de LIKE para que un % o _ dentro del SKU no funcione como comodín)
  if exists (select 1 from public.catalogo_maestro where length(btrim(sku)) >= c_sku_min and strpos(p_nombre, sku) > 0) then
    return query select 'Seasons'::text, 'nombre_contiene_sku_maestro'::text;
    return;
  end if;

  -- ESCALÓN 5c: lo mismo con el catálogo de Liverpool
  if exists (select 1 from public.catalogo_liverpool where length(btrim(sku)) >= c_sku_min and strpos(p_nombre, sku) > 0) then
    return query select 'Seasons'::text, 'nombre_contiene_sku_liverpool'::text;
    return;
  end if;

  -- ESCALÓN 6 (TOLERANCIA APLICADA): nombre parcial + precio original
  if p_nombre is not null and trim(p_nombre) <> '' and p_precio_sin_descuento > 0 then
    if exists (
      select 1 from public.catalogo_maestro
      where abs(precio_publico - p_precio_sin_descuento) <= 1.00
        and (nombre_producto ilike '%' || p_nombre || '%' or p_nombre ilike '%' || nombre_producto || '%')
    ) then
      return query select 'Seasons'::text, 'nombre_precio_catalogo'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 7 (TOLERANCIA APLICADA): abreviatura "S " + precio original
  if (p_nombre ilike 'S %' or p_nombre ilike '% S %') and p_precio_sin_descuento > 0 then
    if exists (select 1 from public.catalogo_maestro where abs(precio_publico - p_precio_sin_descuento) <= 1.00) then
      return query select 'Seasons'::text, 'abreviatura_s_precio'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 8 (TOLERANCIA APLICADA): contra el catálogo de sell-out
  if p_nombre is not null and trim(p_nombre) <> '' then
    if exists (
      select 1 from public.catalogo_sellout cs, unnest(cs.precios_historicos_con_iva) as p
      where (abs(p - p_precio_unitario) <= 1.00 or abs(p - p_precio_sin_descuento) <= 1.00)
        and (
          cs.producto ilike '%' || p_nombre || '%'
          or p_nombre ilike '%' || cs.producto || '%'
          or p_nombre ilike 'S %'
          or p_nombre ilike '% S %'
        )
    ) then
      return query select 'Seasons'::text, 'catalogo_sellout'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 9 (RESCATE): "raíz" (primeros 10 caracteres) + precio
  if p_nombre is not null and length(trim(p_nombre)) >= 8 and p_precio_sin_descuento > 0 then
    if exists (
      select 1 from public.catalogo_maestro
      where abs(precio_publico - p_precio_sin_descuento) <= 1.00
        and left(trim(p_nombre), 10) ilike left(nombre_producto, 10)
    ) then
      return query select 'Seasons'::text, 'raiz_precio_catalogo'::text;
      return;
    end if;

    if exists (
      select 1 from public.catalogo_sellout cs, unnest(cs.precios_historicos_con_iva) as p
      where (abs(p - p_precio_unitario) <= 1.00 or abs(p - p_precio_sin_descuento) <= 1.00)
        and left(trim(p_nombre), 10) ilike left(cs.producto, 10)
    ) then
      return query select 'Seasons'::text, 'raiz_precio_sellout'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 10 (NUEVO · APRENDIDO): mismo nombre y precio que un artículo ya clasificado como Seasons
  --   (cualquiera: el clasificador, o corregido a mano). Precio: el original, con tolerancia de $1.00.
  if p_precio_sin_descuento > 0 and btrim(coalesce(p_nombre, '')) <> '' then
    if exists (
      select 1
        from public.ticket_item ti
       where ti.clasificado = true
         and lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons'
         and ti.id <> coalesce(p_item_id, -1)
         and abs(ti.precio_sin_descuento - p_precio_sin_descuento) <= 1.00
         and public.nombres_equivalentes(ti.nombre, p_nombre)
    ) then
      return query select 'Seasons'::text, 'aprendido'::text;
      return;
    end if;
  end if;

  return query select null::text, null::text;  -- ningún filtro coincidió
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) from public, anon, authenticated, service_role;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to public;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to anon;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to authenticated;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to service_role;
