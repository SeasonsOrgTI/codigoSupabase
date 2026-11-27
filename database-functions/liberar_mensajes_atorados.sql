set check_function_bodies = false;

-- public.liberar_mensajes_atorados(p_minutos integer)
CREATE OR REPLACE FUNCTION public.liberar_mensajes_atorados(p_minutos integer DEFAULT 15)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  n integer;
begin
  if p_minutos is null or p_minutos < 1 then raise exception 'p_minutos debe ser al menos 1'; end if;
  update public.mensajes_crudos
     set status = case when coalesce(intentos_fallidos, 0) + 1 >= 3 then 'dlq' else 'pendiente' end,
         intentos_fallidos = coalesce(intentos_fallidos, 0) + 1,
         ultimo_error = 'atorado_en_proceso',
         en_proceso_desde = null
   where status = 'en_proceso'
     and en_proceso_desde is not null
     and en_proceso_desde < now() - make_interval(mins => p_minutos);
  get diagnostics n = row_count;
  return n;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.liberar_mensajes_atorados(p_minutos integer) from public, anon, authenticated, service_role;
grant execute on function public.liberar_mensajes_atorados(p_minutos integer) to service_role;
