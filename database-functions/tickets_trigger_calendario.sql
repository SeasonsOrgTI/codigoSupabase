set check_function_bodies = false;

-- public.tickets_trigger_calendario()
CREATE OR REPLACE FUNCTION public.tickets_trigger_calendario()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d       record;
  v_ant   text;
  v_nueva text;
begin
  if new.sucursal_origen = 'manual' then
    return new;            -- una decisión de una persona no se pisa
  end if;

  select * into d from public.ticket_calendario_decision(new.promovendedora_id, new.creado_el);
  if not d.aplica then
    return new;            -- una sola sucursal: queda la que puso el procesador, como siempre
  end if;

  new.sucursal_procesador_id := new.sucursal_id;     -- lo que asignó el procesador, por si hay que volver a ello
  if d.sucursal_id is null then
    new.sucursal_origen := 'procesador';             -- el calendario no puede decidir: se queda la del procesador
    return new;
  end if;

  select nombre into v_ant   from public.sucursales where id = new.sucursal_id;
  select nombre into v_nueva from public.sucursales where id = d.sucursal_id;
  insert into public.ticket_sucursal_bitacora (
    ticket_id, promovendedora_id, tipo_cambio,
    sucursal_anterior_id, sucursal_anterior_nombre, origen_anterior, sucursal_nueva_id, sucursal_nueva_nombre,
    usuario_nombre, usuario_rol, motivo
  ) values (
    new.id, new.promovendedora_id, 'calendario',
    new.sucursal_id, v_ant, new.sucursal_origen, d.sucursal_id, v_nueva,
    'Calendario de visitas', 'sistema', 'ticket_nuevo'
  );

  new.sucursal_id := d.sucursal_id;
  new.sucursal_origen := 'calendario';
  new.sucursal_clasificada_por := null;
  new.sucursal_clasificada_el := now();
  return new;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.tickets_trigger_calendario() from public, anon, authenticated, service_role;
grant execute on function public.tickets_trigger_calendario() to service_role;
