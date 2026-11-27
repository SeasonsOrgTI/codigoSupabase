set check_function_bodies = false;

-- public.promovendedoras_uso()
CREATE OR REPLACE FUNCTION public.promovendedoras_uso()
 RETURNS TABLE(promovendedora_id text, tickets bigint, ultimo_ticket timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.promovendedora_id::text, count(*)::bigint, max(t.creado_el)
    from public.tickets t
   where t.promovendedora_id is not null
   group by t.promovendedora_id;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedoras_uso() from public, anon, authenticated, service_role;
grant execute on function public.promovendedoras_uso() to service_role;
