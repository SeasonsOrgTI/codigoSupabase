set check_function_bodies = false;

-- public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone)
CREATE OR REPLACE FUNCTION public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d jsonb; w jsonb; x jsonb;
  v_mes_id bigint;
begin
  for d in select value from jsonb_array_elements(coalesce(p_docs, '[]'::jsonb)) loop
    delete from metas_dia
     where promovendedora_id = d->>'p' and tipo = d->>'tipo'
       and fecha between (d->>'fecha_inicio')::date and (d->>'fecha_fin')::date;
    select id into v_mes_id from metas_mes
     where promovendedora_id = d->>'p' and tipo = d->>'tipo'
       and anio = (d->>'anio')::int and mes = (d->>'mes')::int;
    if v_mes_id is not null then
      delete from metas_semana where meta_mes_id = v_mes_id;
    end if;

    if coalesce((d->>'borrar')::boolean, false) then      -- el mes queda sin meta de este tipo
      if v_mes_id is not null then delete from metas_mes where id = v_mes_id; end if;
      continue;
    end if;

    if v_mes_id is null then
      insert into metas_mes (tipo, promovendedora_id, supervisora_id, anio, mes, semana_iso_inicio, semana_iso_fin,
                             fecha_inicio, fecha_fin, monto, actualizado_el, actualizado_por)
      values (d->>'tipo', d->>'p', nullif(d->>'supervisora_id', '')::bigint, (d->>'anio')::int, (d->>'mes')::int,
              (d->>'semana_iso_inicio')::int, (d->>'semana_iso_fin')::int,
              (d->>'fecha_inicio')::date, (d->>'fecha_fin')::date, (d->>'monto')::numeric, p_ahora, p_usuario)
      returning id into v_mes_id;
    else
      update metas_mes
         set supervisora_id = nullif(d->>'supervisora_id', '')::bigint,
             semana_iso_inicio = (d->>'semana_iso_inicio')::int, semana_iso_fin = (d->>'semana_iso_fin')::int,
             fecha_inicio = (d->>'fecha_inicio')::date, fecha_fin = (d->>'fecha_fin')::date,
             monto = (d->>'monto')::numeric, actualizado_el = p_ahora, actualizado_por = p_usuario
       where id = v_mes_id;
    end if;

    for w in select value from jsonb_array_elements(coalesce(d->'w', '[]'::jsonb)) loop
      insert into metas_semana (meta_mes_id, tipo, promovendedora_id, anio_iso, semana_iso, semana_inicio, semana_fin, monto, actualizado_el)
      values (v_mes_id, d->>'tipo', d->>'p', (w->>'anio_iso')::int, (w->>'semana_iso')::int,
              (w->>'inicio')::date, (w->>'fin')::date, (w->>'monto')::numeric, p_ahora);
    end loop;

    for x in select value from jsonb_array_elements(coalesce(d->'d', '[]'::jsonb)) loop
      insert into metas_dia (meta_semana_id, tipo, promovendedora_id, fecha, monto, actualizado_el)
      values ((select id from metas_semana where meta_mes_id = v_mes_id and semana_inicio = (x->>'semana_inicio')::date),
              d->>'tipo', d->>'p', (x->>'fecha')::date, (x->>'monto')::numeric, p_ahora);
    end loop;
  end loop;

  insert into metas_bitacora (fecha_hora, usuario_id, rol, accion, tipo_meta, promovendedora_id, periodo, nivel, clave,
                              valor_anterior, valor_nuevo, detalle, origen)
  select p_ahora, p_usuario, b.rol, b.accion, b.tipo_meta, b.promovendedora_id, b.periodo, b.nivel, b.clave::date,
         b.valor_anterior, b.valor_nuevo, b.detalle, coalesce(b.origen, 'dashboard')
    from jsonb_to_recordset(coalesce(p_bitacora, '[]'::jsonb))
         as b(rol text, accion text, tipo_meta text, promovendedora_id text, periodo text, nivel text, clave text,
              valor_anterior numeric, valor_nuevo numeric, detalle text, origen text);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone) to service_role;
