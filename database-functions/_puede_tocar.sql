set check_function_bodies = false;

-- public._puede_tocar(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public._puede_tocar(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  t record;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public._perfil_alcance(p_objetivo);
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if p_actor = p_objetivo then return jsonb_build_object('ok', false, 'error', 'usuario_propio'); end if;
  if not (t.permisos <@ a.permisos) or not (a.todas or (not t.todas and t.zonas <@ a.zonas)) then
    return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_usuario');
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._puede_tocar(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public._puede_tocar(p_actor uuid, p_objetivo uuid) to service_role;
