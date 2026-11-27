set check_function_bodies = false;

-- public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a   record;
  t   record;
  v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  v_r := public._puede_tocar(p_actor, p_objetivo);
  if v_r is not null then return v_r; end if;
  select * into a from public._perfil_alcance(p_actor);
  select * into t from public._perfil_alcance(p_objetivo);
  update public.perfiles set cambiar_password = true, actualizado_el = now() where id = p_objetivo;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'password_restablecida', 'usuario', p_objetivo::text, t.nombre, jsonb_build_object('email', t.email));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid) to service_role;
