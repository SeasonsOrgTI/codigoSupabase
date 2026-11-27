set check_function_bodies = false;

-- public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
CREATE OR REPLACE FUNCTION public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
 RETURNS text
 LANGUAGE sql
AS $function$
  select d.marca
    from public.clasificar_marca_item_detalle(p_item_id, p_nombre, p_sku, p_origen, p_precio_unitario, p_precio_sin_descuento) d;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) from public, anon, authenticated, service_role;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to public;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to anon;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to authenticated;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to service_role;
