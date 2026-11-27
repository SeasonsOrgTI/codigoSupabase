set check_function_bodies = false;

-- public._vis_hora(t text)
CREATE OR REPLACE FUNCTION public._vis_hora(t text)
 RETURNS time without time zone
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  if t is null or t !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$' then return null; end if;
  return t::time;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._vis_hora(t text) from public, anon, authenticated, service_role;
grant execute on function public._vis_hora(t text) to service_role;
