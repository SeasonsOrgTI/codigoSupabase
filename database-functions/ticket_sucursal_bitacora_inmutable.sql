set check_function_bodies = false;

-- public.ticket_sucursal_bitacora_inmutable()
CREATE OR REPLACE FUNCTION public.ticket_sucursal_bitacora_inmutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'La bitácora de sucursales de tickets no se puede modificar ni borrar';
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_sucursal_bitacora_inmutable() from public, anon, authenticated, service_role;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to public;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to anon;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to authenticated;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to service_role;
