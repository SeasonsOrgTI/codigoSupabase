set check_function_bodies = false;

-- public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date)
CREATE OR REPLACE FUNCTION public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t        record;
  d        record;
  v_suc    bigint;
  v_origen text;
  v_ant    text;
  v_nueva  text;
  v_n      integer := 0;
begin
  for t in
    select * from public.tickets
     where promovendedora_id = p_promovendedora
       and creado_el >= (p_fecha::timestamp at time zone 'America/Mexico_City')
       and creado_el <  ((p_fecha + 1)::timestamp at time zone 'America/Mexico_City')
       and sucursal_origen in ('calendario', 'procesador')
     order by id
       for update
  loop
    select * into d from public.ticket_calendario_decision(t.promovendedora_id, t.creado_el);
    continue when not d.aplica;
    if d.sucursal_id is not null then
      v_suc := d.sucursal_id;                  v_origen := 'calendario';
    else
      v_suc := t.sucursal_procesador_id;       v_origen := 'procesador';   -- el calendario dejó de decidir: vuelve a la sucursal del procesador
    end if;
    continue when v_suc is not distinct from t.sucursal_id and v_origen = t.sucursal_origen;

    select nombre into v_ant   from public.sucursales where id = t.sucursal_id;
    select nombre into v_nueva from public.sucursales where id = v_suc;

    update public.tickets
       set sucursal_id = v_suc,
           sucursal_origen = v_origen,
           sucursal_clasificada_por = null,
           sucursal_clasificada_el = case when v_origen = 'calendario' then now() end
     where id = t.id;

    insert into public.ticket_sucursal_bitacora (
      ticket_id, promovendedora_id, tipo_cambio,
      sucursal_anterior_id, sucursal_anterior_nombre, origen_anterior, sucursal_nueva_id, sucursal_nueva_nombre,
      usuario_nombre, usuario_rol, motivo
    ) values (
      t.id, t.promovendedora_id, case when v_origen = 'calendario' then 'calendario' else 'calendario_sin_visita' end,
      t.sucursal_id, v_ant, t.sucursal_origen, v_suc, v_nueva,
      'Calendario de visitas', 'sistema', 'calendario_editado'
    );
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date) from public, anon, authenticated, service_role;
grant execute on function public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date) to service_role;
