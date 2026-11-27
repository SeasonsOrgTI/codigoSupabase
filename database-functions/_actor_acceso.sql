set check_function_bodies = false;

-- public._actor_acceso(p_actor uuid)
CREATE OR REPLACE FUNCTION public._actor_acceso(p_actor uuid)
 RETURNS TABLE(activo boolean, nombre text, email text, rol_id uuid, permisos text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.activo,
         coalesce(nullif(btrim(p.nombre), ''), p.email::text),
         p.email::text,
         p.rol_id,
         coalesce((select array_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '{}'::text[])
    from public.perfiles p
   where p.id = p_actor;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._actor_acceso(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public._actor_acceso(p_actor uuid) to service_role;
