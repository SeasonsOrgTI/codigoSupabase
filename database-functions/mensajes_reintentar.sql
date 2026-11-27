set check_function_bodies = false;

-- public.mensajes_reintentar(p_actor uuid, p_ids bigint[])
CREATE OR REPLACE FUNCTION public.mensajes_reintentar(p_actor uuid, p_ids bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a          record;
  r          record;
  v_ids      bigint[];
  v_ok       bigint[] := '{}';
  v_omitidos jsonb := '[]'::jsonb;
  v_log      jsonb := '[]'::jsonb;
  v_vistos   bigint[] := '{}';
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('mensajes.reintentar' = any (a.permisos)) or not ('mensajes.ver' = any (a.permisos))
     or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  v_ids := array(select distinct x from unnest(coalesce(p_ids, '{}'::bigint[])) x where x is not null and x > 0 order by x);
  if coalesce(array_length(v_ids, 1), 0) < 1 or array_length(v_ids, 1) > 200 then
    return jsonb_build_object('ok', false, 'error', 'ids_invalidos');
  end if;

  -- se bloquean las filas para que el procesador no las toque a la vez
  for r in
    select m.id, m.telefono_promovendedora as tel, m.status, m.ultimo_error, p.id as prom_id, p.nombre as prom_nombre, p.zona_id
      from public.mensajes_crudos m
      left join public.promovendedoras p on p.telefono = m.telefono_promovendedora
     where m.id = any (v_ids)
     order by m.id
       for update of m
  loop
    v_vistos := v_vistos || r.id;
    if r.status is distinct from 'dlq' then
      v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'no_esta_en_error');
    elsif not a.todas and (r.zona_id is null or not (r.zona_id = any (a.zonas))) then
      v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'fuera_de_alcance');
    else
      update public.mensajes_crudos set status = 'pendiente', intentos_fallidos = 0, ultimo_error = null, en_proceso_desde = null where id = r.id;
      v_ok := v_ok || r.id;
      v_log := v_log || jsonb_build_object('id', r.id, 'tel', r.tel, 'prom_id', r.prom_id, 'prom_nombre', r.prom_nombre, 'error', left(coalesce(r.ultimo_error, ''), 300));
    end if;
  end loop;

  -- los que no existen
  for r in select x as id from unnest(v_ids) x where not (x = any (v_vistos)) loop
    v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'no_encontrado');
  end loop;

  -- bitácora: una fila por promovendedora (o por teléfono, si no está registrado)
  if jsonb_array_length(v_log) > 0 then
    insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
    select p_actor, a.nombre, a.email, 'mensaje_reintentado', 'promovendedora', g.prom_id, coalesce(g.prom_nombre, g.tel),
           jsonb_build_object('telefono', g.tel, 'mensajes', g.mensajes)
      from (select x.tel, x.prom_id, x.prom_nombre,
                   jsonb_agg(jsonb_build_object('id', x.id, 'error', x.error) order by x.id) as mensajes
              from jsonb_to_recordset(v_log) as x(id bigint, tel text, prom_id text, prom_nombre text, error text)
             group by x.tel, x.prom_id, x.prom_nombre) g;
  end if;

  return jsonb_build_object('ok', true, 'reiniciados', coalesce(array_length(v_ok, 1), 0), 'ids', to_jsonb(v_ok), 'omitidos', v_omitidos);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.mensajes_reintentar(p_actor uuid, p_ids bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.mensajes_reintentar(p_actor uuid, p_ids bigint[]) to service_role;
