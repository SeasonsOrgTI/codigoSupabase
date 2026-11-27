set check_function_bodies = false;

-- public.sellout_commit_sync(expected_rows integer)
CREATE OR REPLACE FUNCTION public.sellout_commit_sync(expected_rows integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_staging_rows integer;
BEGIN
  -- Validar filas
  SELECT count(*) INTO v_staging_rows FROM public.sellout_liverpool_staging;
  IF v_staging_rows != expected_rows THEN
    RAISE EXCEPTION 'Discrepancia: Deno mandó %, pero llegaron %', expected_rows, v_staging_rows;
  END IF;

  -- EL INTERCAMBIO MÁGICO
  TRUNCATE TABLE public.sellout_liverpool;
  INSERT INTO public.sellout_liverpool SELECT * FROM public.sellout_liverpool_staging;
  TRUNCATE TABLE public.sellout_liverpool_staging;

  -- Log de éxito
  INSERT INTO public.sellout_sync_logs (status, rows_processed) VALUES ('SUCCESS', v_staging_rows);

EXCEPTION WHEN OTHERS THEN
  INSERT INTO public.sellout_sync_logs (status, rows_processed, error_message) VALUES ('FAILED', 0, SQLERRM);
  RAISE;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_commit_sync(expected_rows integer) from public, anon, authenticated, service_role;
grant execute on function public.sellout_commit_sync(expected_rows integer) to service_role;
