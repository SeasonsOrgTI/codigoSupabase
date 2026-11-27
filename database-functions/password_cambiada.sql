set check_function_bodies = false;

-- public.password_cambiada(p_usuario uuid)
CREATE OR REPLACE FUNCTION public.password_cambiada(p_usuario uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t record;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into t from public._perfil_alcance(p_usuario);
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  update public.perfiles set cambiar_password = false, actualizado_el = now() where id = p_usuario and cambiar_password;
  if found then
    insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
    values (p_usuario, t.nombre, t.email, 'password_cambiada', 'usuario', p_usuario::text, t.nombre, jsonb_build_object('email', t.email));
  end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.password_cambiada(p_usuario uuid) from public, anon, authenticated, service_role;
grant execute on function public.password_cambiada(p_usuario uuid) to service_role;
