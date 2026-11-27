set check_function_bodies = false;

-- public.sellout_prep_staging()
CREATE OR REPLACE FUNCTION public.sellout_prep_staging()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  TRUNCATE TABLE public.sellout_liverpool_staging;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_prep_staging() from public, anon, authenticated, service_role;
grant execute on function public.sellout_prep_staging() to service_role;
