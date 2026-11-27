set check_function_bodies = false;

-- public._vis_fecha(t text)
CREATE OR REPLACE FUNCTION public._vis_fecha(t text)
 RETURNS date
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  if t is null or t !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return null; end if;
  return t::date;
exception when others then return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._vis_fecha(t text) from public, anon, authenticated, service_role;
grant execute on function public._vis_fecha(t text) to service_role;
