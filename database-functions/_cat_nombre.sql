set check_function_bodies = false;

-- public._cat_nombre(t text)
CREATE OR REPLACE FUNCTION public._cat_nombre(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select nullif(regexp_replace(btrim(coalesce(t, '')), '\s+', ' ', 'g'), '');
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._cat_nombre(t text) from public, anon, authenticated, service_role;
grant execute on function public._cat_nombre(t text) to service_role;
