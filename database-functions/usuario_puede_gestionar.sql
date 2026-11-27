set check_function_bodies = false;

-- public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  v_r := public._puede_tocar(p_actor, p_objetivo);
  return coalesce(v_r, jsonb_build_object('ok', true));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid) to service_role;
