set check_function_bodies = false;

-- public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v      public.ticket_item%rowtype;
  v_act  text;
  v_tipo text;
begin
  if p_marca is null or p_marca not in ('Seasons', 'Externa') then
    return jsonb_build_object('ok', false, 'error', 'marca_invalida');
  end if;
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;

  -- bloquea el artículo hasta terminar: dos personas no pueden cambiarlo a la vez
  select * into v from public.ticket_item where id = p_item_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  v_act := nullif(btrim(coalesce(v.marca_tipo, '')), '');

  -- alguien lo cambió mientras el usuario lo veía
  if lower(coalesce(v_act, '')) <> lower(coalesce(nullif(btrim(coalesce(p_esperado, '')), ''), '')) then
    return jsonb_build_object('ok', false, 'error', 'conflicto', 'actual', v_act);
  end if;

  -- qué tipo de cambio es (null = no hay cambio real)
  v_tipo := case
    when lower(coalesce(v_act, '')) = lower(p_marca) then null                    -- ya tiene esa clasificación
    when p_marca = 'Seasons' and v_act is null       then 'sin_clasificar_a_seasons'
    when p_marca = 'Seasons'                          then 'externa_a_seasons'
    when v_act is null                                then 'sin_clasificar_a_externa'
    when lower(v_act) = 'seasons'                     then 'seasons_a_externa'
    else null                                                                      -- ya era externo con otra etiqueta
  end;

  if v_tipo is null then
    return jsonb_build_object(
      'ok', true, 'cambio', false,
      'item', jsonb_build_object('id', v.id, 'marca_tipo', v.marca_tipo, 'clasificado', v.clasificado, 'clasificacion_manual', v.clasificacion_manual)
    );
  end if;

  update public.ticket_item
     set marca_tipo = p_marca, clasificado = true, clasificacion_manual = true
   where id = v.id;

  insert into public.ticket_item_bitacora (
    ticket_item_id, ticket_id, nombre_item, sku, tipo_cambio, valor_anterior, valor_nuevo,
    usuario_id, usuario_email, usuario_nombre, usuario_rol
  ) values (
    v.id, v.ticket_id, v.nombre, v.sku, v_tipo, v.marca_tipo, p_marca,
    p_usuario, p_email, p_nombre, p_rol
  );

  return jsonb_build_object(
    'ok', true, 'cambio', true, 'tipoCambio', v_tipo,
    'item', jsonb_build_object('id', v.id, 'marca_tipo', p_marca, 'clasificado', true, 'clasificacion_manual', true)
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;
