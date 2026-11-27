set check_function_bodies = false;

-- public._seg_ids_o_sin_ok(v jsonb)
CREATE OR REPLACE FUNCTION public._seg_ids_o_sin_ok(v jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_typeof(v) = 'array' and jsonb_array_length(v) <= 50
     and not exists (select 1 from jsonb_array_elements(v) e where not ((jsonb_typeof(e) = 'number' and (e #>> '{}') ~ '^[0-9]{1,15}$') or (jsonb_typeof(e) = 'string' and (e #>> '{}') = 'sin')));
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._seg_ids_o_sin_ok(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public._seg_ids_o_sin_ok(v jsonb) to service_role;
