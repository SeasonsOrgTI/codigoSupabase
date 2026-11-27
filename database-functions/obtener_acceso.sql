set check_function_bodies = false;

-- public.obtener_acceso(p_usuario uuid)
CREATE OR REPLACE FUNCTION public.obtener_acceso(p_usuario uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'id',              p.id,
           'email',           p.email,
           'nombre',          p.nombre,
           'activo',          p.activo,
           'rolId',           r.id,
           'rol',             r.nombre,
           'todasLasZonas',   p.todas_las_zonas,
           'cambiarPassword', p.cambiar_password,
           'zonas',    coalesce((select jsonb_agg(uz.zona_id order by uz.zona_id) from public.usuario_zonas uz where uz.usuario_id = p.id), '[]'::jsonb),
           'permisos', coalesce((select jsonb_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '[]'::jsonb)
         )
    from public.perfiles p
    join public.roles r on r.id = p.rol_id
   where p.id = p_usuario;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.obtener_acceso(p_usuario uuid) from public, anon, authenticated, service_role;
grant execute on function public.obtener_acceso(p_usuario uuid) to service_role;
