set check_function_bodies = false;

-- public.obtener_telefonos_listos()
CREATE OR REPLACE FUNCTION public.obtener_telefonos_listos()
 RETURNS TABLE(telefono_promovendedora character varying)
 LANGUAGE sql
AS $function$
  SELECT DISTINCT m.telefono_promovendedora
  FROM public.mensajes_crudos m
  WHERE m.status = 'pendiente'
    AND m.intentos_fallidos < 3
    AND NOT EXISTS (
      SELECT 1 
      FROM public.mensajes_crudos sub
      WHERE sub.telefono_promovendedora = m.telefono_promovendedora
        AND sub.status = 'pendiente'
        AND sub.created_at > (NOW() - INTERVAL '3 minutes')
    )
  LIMIT 5;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.obtener_telefonos_listos() from public, anon, authenticated, service_role;
grant execute on function public.obtener_telefonos_listos() to public;
grant execute on function public.obtener_telefonos_listos() to anon;
grant execute on function public.obtener_telefonos_listos() to authenticated;
grant execute on function public.obtener_telefonos_listos() to service_role;
