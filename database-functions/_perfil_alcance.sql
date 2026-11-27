set check_function_bodies = false;

-- public._perfil_alcance(p_id uuid)
CREATE OR REPLACE FUNCTION public._perfil_alcance(p_id uuid)
 RETURNS TABLE(activo boolean, nombre text, email text, rol_id uuid, permisos text[], todas boolean, zonas bigint[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.activo,
         coalesce(nullif(btrim(p.nombre), ''), p.email::text),
         p.email::text,
         p.rol_id,
         coalesce((select array_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '{}'::text[]),
         p.todas_las_zonas,
         coalesce((select array_agg(uz.zona_id order by uz.zona_id) from public.usuario_zonas uz where uz.usuario_id = p.id), '{}'::bigint[])
    from public.perfiles p
   where p.id = p_id;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._perfil_alcance(p_id uuid) from public, anon, authenticated, service_role;
grant execute on function public._perfil_alcance(p_id uuid) to service_role;
