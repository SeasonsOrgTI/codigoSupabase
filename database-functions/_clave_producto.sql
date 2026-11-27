set check_function_bodies = false;

-- public._clave_producto(p_sku text, p_nombre text)
CREATE OR REPLACE FUNCTION public._clave_producto(p_sku text, p_nombre text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when nullif(btrim(coalesce(p_sku, '')), '') is not null then 'sku:' || upper(btrim(p_sku))
              else 'nombre:' || lower(regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g')) end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._clave_producto(p_sku text, p_nombre text) from public, anon, authenticated, service_role;
grant execute on function public._clave_producto(p_sku text, p_nombre text) to service_role;
