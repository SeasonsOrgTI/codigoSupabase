set check_function_bodies = false;

-- public._seg_ids_ok(v jsonb)
CREATE OR REPLACE FUNCTION public._seg_ids_ok(v jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_typeof(v) = 'array' and jsonb_array_length(v) between 1 and 200
     and not exists (select 1 from jsonb_array_elements(v) e where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]{1,15}$');
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._seg_ids_ok(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public._seg_ids_ok(v jsonb) to service_role;
