set check_function_bodies = false;

-- public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone)
CREATE OR REPLACE FUNCTION public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone)
 RETURNS TABLE(aplica boolean, sucursal_id bigint, caso text, fecha date, hora time without time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n       integer;
  v_dia     date;
  v_hora    time;
  v_visitas integer;
  v_suc     bigint;
begin
  v_dia  := (coalesce(p_creado_el, now()) at time zone 'America/Mexico_City')::date;
  v_hora := (coalesce(p_creado_el, now()) at time zone 'America/Mexico_City')::time;

  select count(distinct ps.sucursal_id) into v_n
    from public.promovendedora_sucursal ps
   where ps.promovendedora_id = p_promovendedora and coalesce(ps.estatus, 'activa') = 'activa';
  if v_n < 2 then
    return query select false, null::bigint, 'una_sucursal'::text, v_dia, v_hora;
    return;
  end if;

  -- la visita cuyo horario contiene la hora del ticket (si dos visitas pegadas se tocan justo en la hora, gana la que empieza después)
  select v.sucursal_id into v_suc
    from public.promovendedora_visitas v
   where v.promovendedora_id = p_promovendedora and v.fecha = v_dia and v_hora between v.hora_inicio and v.hora_fin
   order by v.hora_inicio desc
   limit 1;
  if v_suc is not null then
    return query select true, v_suc, 'en_horario'::text, v_dia, v_hora;
    return;
  end if;

  select count(*) into v_visitas from public.promovendedora_visitas v where v.promovendedora_id = p_promovendedora and v.fecha = v_dia;
  if v_visitas = 0 then
    return query select true, null::bigint, 'sin_visita'::text, v_dia, v_hora;
  elsif v_visitas = 1 then
    select v.sucursal_id into v_suc from public.promovendedora_visitas v where v.promovendedora_id = p_promovendedora and v.fecha = v_dia;
    return query select true, v_suc, 'fuera_de_horario_una_visita'::text, v_dia, v_hora;
  else
    return query select true, null::bigint, 'fuera_de_horario_varias_visitas'::text, v_dia, v_hora;
  end if;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone) to service_role;
