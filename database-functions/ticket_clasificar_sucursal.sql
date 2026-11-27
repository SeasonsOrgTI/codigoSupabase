set check_function_bodies = false;

-- public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v        public.tickets%rowtype;
  v_ant    text;
  v_sec    text;
  v_nueva  text;
  v_tipo   text;
  v_zona   text;
  v_origen text;
begin
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;

  -- bloquea el ticket hasta terminar: dos personas no pueden clasificarlo a la vez
  select * into v from public.tickets where id = p_ticket_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  select nombre into v_ant from public.sucursales where id = v.sucursal_id;

  -- alguien lo cambió mientras la persona lo veía
  if v.sucursal_id is distinct from p_esperada then
    return jsonb_build_object('ok', false, 'error', 'conflicto',
      'actual', case when v.sucursal_id is null then null else jsonb_build_object('id', v.sucursal_id, 'nombre', v_ant) end);
  end if;

  if p_sucursal_id is not null then
    select nombre into v_nueva from public.sucursales where id = p_sucursal_id;
    if not found then
      return jsonb_build_object('ok', false, 'error', 'sucursal_no_encontrada');
    end if;
  end if;

  -- qué tipo de cambio es (null = no hay nada que hacer)
  v_tipo := case
    when p_sucursal_id is null and v.sucursal_id is null and v.sucursal_secundaria_id is null then null
    when p_sucursal_id is null                                                                  then 'sin_clasificar'
    when p_sucursal_id = v.sucursal_id and v.sucursal_origen = 'manual' and v.sucursal_secundaria_id is null then null
    when p_sucursal_id = v.sucursal_id                                                          then 'confirmacion'
    else 'cambio'
  end;

  if v_tipo is null then
    select coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada') into v_zona
      from public.tickets t
      left join public.sucursales s1 on s1.id = t.sucursal_id
      left join public.zonas z1 on z1.id = s1.zona_id
      left join public.promovendedoras p on p.id = t.promovendedora_id
      left join public.zonas zp on zp.id = p.zona_id
     where t.id = v.id;
    return jsonb_build_object('ok', true, 'cambio', false,
      'ticket', jsonb_build_object('id', v.id, 'sucursal', case when v.sucursal_id is null then null else jsonb_build_object('id', v.sucursal_id, 'nombre', v_ant) end,
                                   'zona', v_zona, 'origen', v.sucursal_origen));
  end if;

  select nombre into v_sec from public.sucursales where id = v.sucursal_secundaria_id;

  -- 'manual' = una persona decidió; al quitar la sucursal no hay decisión, así que el ticket vuelve a quedar sin clasificar
  v_origen := case when v_tipo = 'sin_clasificar' then null else 'manual' end;

  update public.tickets
     set sucursal_id = p_sucursal_id,
         sucursal_secundaria_id = null,
         sucursal_origen = v_origen,
         sucursal_clasificada_por = case when v_origen is null then null else p_usuario end,
         sucursal_clasificada_el  = case when v_origen is null then null else now() end
   where id = v.id;

  insert into public.ticket_sucursal_bitacora (
    ticket_id, promovendedora_id, tipo_cambio,
    sucursal_anterior_id, sucursal_anterior_nombre, sucursal_secundaria_anterior_id, sucursal_secundaria_anterior_nombre, origen_anterior,
    sucursal_nueva_id, sucursal_nueva_nombre, usuario_id, usuario_email, usuario_nombre, usuario_rol
  ) values (
    v.id, v.promovendedora_id, v_tipo,
    v.sucursal_id, v_ant, v.sucursal_secundaria_id, v_sec, v.sucursal_origen,
    p_sucursal_id, v_nueva, p_usuario, p_email, p_nombre, p_rol
  );

  -- la zona que muestra la plataforma es la de la sucursal; si no tiene, la de la promotora
  select coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada') into v_zona
    from public.tickets t
    left join public.sucursales s1 on s1.id = t.sucursal_id
    left join public.zonas z1 on z1.id = s1.zona_id
    left join public.promovendedoras p on p.id = t.promovendedora_id
    left join public.zonas zp on zp.id = p.zona_id
   where t.id = v.id;

  return jsonb_build_object('ok', true, 'cambio', true, 'tipoCambio', v_tipo,
    'ticket', jsonb_build_object('id', v.id, 'sucursal', case when p_sucursal_id is null then null else jsonb_build_object('id', p_sucursal_id, 'nombre', v_nueva) end,
                                 'zona', v_zona, 'origen', v_origen));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;
