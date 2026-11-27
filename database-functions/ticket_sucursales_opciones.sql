set check_function_bodies = false;

-- public.ticket_sucursales_opciones(p_ticket_id bigint)
CREATE OR REPLACE FUNCTION public.ticket_sucursales_opciones(p_ticket_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v        public.tickets%rowtype;
  d        record;
  v_quien  text;
  v_cuando timestamptz;
begin
  select * into v from public.tickets where id = p_ticket_id;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  -- quién clasificó o confirmó la sucursal a mano por última vez (la foto del nombre al momento del cambio)
  select coalesce(nullif(btrim(b.usuario_nombre), ''), b.usuario_email), b.creado_el into v_quien, v_cuando
    from public.ticket_sucursal_bitacora b
   where b.ticket_id = v.id and b.tipo_cambio in ('cambio', 'confirmacion')
   order by b.creado_el desc, b.id desc
   limit 1;

  select * into d from public.ticket_calendario_decision(v.promovendedora_id, v.creado_el);

  return jsonb_build_object(
    'ok', true,
    'ticket', jsonb_build_object('id', v.id, 'promovendedoraId', v.promovendedora_id, 'sucursalId', v.sucursal_id, 'origen', v.sucursal_origen,
                                 'clasificadaPor', case when v.sucursal_origen = 'manual' then v_quien end,
                                 'clasificadaEl', case when v.sucursal_origen = 'manual' then coalesce(v.sucursal_clasificada_el, v_cuando) end),
    'calendario', jsonb_build_object(
      'aplica', d.aplica, 'caso', d.caso, 'fecha', d.fecha, 'hora', to_char(d.hora, 'HH24:MI'), 'sucursalId', d.sucursal_id,
      'visitas', coalesce((
        select jsonb_agg(jsonb_build_object('sucursalId', vi.sucursal_id, 'sucursal', s.nombre, 'desde', to_char(vi.hora_inicio, 'HH24:MI'), 'hasta', to_char(vi.hora_fin, 'HH24:MI')) order by vi.hora_inicio)
          from public.promovendedora_visitas vi join public.sucursales s on s.id = vi.sucursal_id
         where vi.promovendedora_id = v.promovendedora_id and vi.fecha = d.fecha
      ), '[]'::jsonb)),
    'asignadas', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena) order by s.cadena nulls last, s.nombre)
        from public.sucursales s
       where s.id in (select ps.sucursal_id from public.promovendedora_sucursal ps
                       where ps.promovendedora_id = v.promovendedora_id and coalesce(ps.estatus, 'activa') = 'activa')
    ), '[]'::jsonb),
    'otras', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena) order by s.cadena nulls last, s.nombre)
        from public.sucursales s
       where s.id not in (select ps.sucursal_id from public.promovendedora_sucursal ps
                           where ps.promovendedora_id = v.promovendedora_id and coalesce(ps.estatus, 'activa') = 'activa')
    ), '[]'::jsonb)
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_sucursales_opciones(p_ticket_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.ticket_sucursales_opciones(p_ticket_id bigint) to service_role;
