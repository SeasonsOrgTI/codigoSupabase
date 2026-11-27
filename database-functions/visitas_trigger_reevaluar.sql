set check_function_bodies = false;

-- public.visitas_trigger_reevaluar()
CREATE OR REPLACE FUNCTION public.visitas_trigger_reevaluar()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' then
    perform public.ticket_reevaluar_calendario(new.promovendedora_id, new.fecha);
  elsif tg_op = 'DELETE' then
    perform public.ticket_reevaluar_calendario(old.promovendedora_id, old.fecha);
  else
    perform public.ticket_reevaluar_calendario(old.promovendedora_id, old.fecha);
    if new.promovendedora_id is distinct from old.promovendedora_id or new.fecha is distinct from old.fecha then
      perform public.ticket_reevaluar_calendario(new.promovendedora_id, new.fecha);
    end if;
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visitas_trigger_reevaluar() from public, anon, authenticated, service_role;
grant execute on function public.visitas_trigger_reevaluar() to service_role;
