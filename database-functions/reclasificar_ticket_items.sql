set check_function_bodies = false;

-- public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_maximo        constant integer := 200;
  v_item          record;
  v_res           jsonb;
  v_cambios       integer := 0;
  v_sin_cambio    integer := 0;
  v_conflictos    jsonb := '[]'::jsonb;
  v_no_encontrados jsonb := '[]'::jsonb;
  v_items         jsonb := '[]'::jsonb;
begin
  if p_marca is null or p_marca not in ('Seasons', 'Externa') then
    return jsonb_build_object('ok', false, 'error', 'marca_invalida');
  end if;
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    return jsonb_build_object('ok', false, 'error', 'sin_articulos');
  end if;
  if jsonb_array_length(p_items) > c_maximo then
    return jsonb_build_object('ok', false, 'error', 'demasiados_articulos');
  end if;

  for v_item in
    select (e ->> 'id')::bigint as id, nullif(e ->> 'esperado', '') as esperado
      from jsonb_array_elements(p_items) e
     order by 1
  loop
    -- el artículo debe pertenecer al ticket
    if not exists (select 1 from public.ticket_item where id = v_item.id and ticket_id = p_ticket_id) then
      v_no_encontrados := v_no_encontrados || to_jsonb(v_item.id);
      continue;
    end if;

    v_res := public.reclasificar_ticket_item(v_item.id, p_marca, v_item.esperado, p_usuario, p_email, p_nombre, p_rol);

    if (v_res ->> 'ok')::boolean then
      if (v_res ->> 'cambio')::boolean then
        v_cambios := v_cambios + 1;
      else
        v_sin_cambio := v_sin_cambio + 1;
      end if;
      v_items := v_items || jsonb_build_array(v_res -> 'item');
    elsif v_res ->> 'error' = 'conflicto' then
      v_conflictos := v_conflictos || jsonb_build_array(jsonb_build_object('id', v_item.id, 'actual', v_res -> 'actual'));
    else
      v_no_encontrados := v_no_encontrados || to_jsonb(v_item.id);
    end if;
  end loop;

  return jsonb_build_object(
    'ok', true,
    'cambios', v_cambios,
    'sinCambio', v_sin_cambio,
    'conflictos', v_conflictos,
    'noEncontrados', v_no_encontrados,
    'items', v_items
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;
