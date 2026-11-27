set check_function_bodies = false;

-- public.sellout_load_batch(payload jsonb)
CREATE OR REPLACE FUNCTION public.sellout_load_batch(payload jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  INSERT INTO public.sellout_liverpool_staging (
    semana_retail, fecha, anio, mes, dia, tienda, zona, modelo, producto, piezas, margen_comercial, venta_bruta, rebaja
  )
  SELECT
    "SemanaRetail", "Fecha", "Año"::smallint, "Mes"::smallint, "Dia"::smallint, 
    "Tienda", "Zona", "Modelo", "Producto", "Piezas"::integer, 
    "MargenComercial"::numeric, "VentaBruta"::numeric, "Rebaja"::numeric
  FROM jsonb_to_recordset(payload) AS x (
    "SemanaRetail" text, "Fecha" text, "Año" text, "Mes" text, "Dia" text,
    "Tienda" text, "Zona" text, "Modelo" text, "Producto" text,
    "Piezas" text, "MargenComercial" text, "VentaBruta" text, "Rebaja" text
  );
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_load_batch(payload jsonb) from public, anon, authenticated, service_role;
grant execute on function public.sellout_load_batch(payload jsonb) to service_role;
