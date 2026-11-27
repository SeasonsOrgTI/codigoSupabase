set check_function_bodies = false;

-- public.ventas_opciones(p_actor uuid)
CREATE OR REPLACE FUNCTION public.ventas_opciones(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('ventas.ver' = any (a.permisos)) or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;
  return (
    with b as (select distinct f.zona, f.sucursales from public._ventas_base(a.todas, a.zonas) f)
    select jsonb_build_object('ok', true,
      'zonas', coalesce((select jsonb_agg(z order by z) from (select distinct zona as z from b where zona <> 'Sin zona') q), '[]'::jsonb),
      'sucursales', coalesce((select jsonb_agg(s order by s) from (select distinct sucursales as s from b where sucursales <> 'Sin sucursal asignada') q), '[]'::jsonb))
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ventas_opciones(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.ventas_opciones(p_actor uuid) to service_role;
