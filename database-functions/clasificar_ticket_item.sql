set check_function_bodies = false;

-- public.clasificar_ticket_item()
CREATE OR REPLACE FUNCTION public.clasificar_ticket_item()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_total_articulos integer;
  v_url_imagen      text;
  v_marca           text;
  v_regla           text;
begin
  -- PASO PREVIO
  select total_articulos, url_imagen
    into v_total_articulos, v_url_imagen
    from public.tickets
   where id = new.ticket_id;

  new.total_articulos_ticket := coalesce(v_total_articulos, 0);

  if v_url_imagen is not null and trim(v_url_imagen) <> '' then
    new.origen_entrada := 'Foto';
  else
    new.origen_entrada := 'Solo Texto';
  end if;

  -- EXTRACCIÓN Y LIMPIEZA DEL NOMBRE
  if new.nombre ~* 'DESC X PROM %[0-9]+' then
    new.descuento_liverpool := substring(new.nombre from 'DESC X PROM %([0-9]+)')::integer;
    new.nombre := trim(regexp_replace(new.nombre, '\s*DESC X PROM %[0-9]+', '', 'i'));
  end if;

  -- ELIMINAR PUNTOS SUSPENSIVOS
  new.nombre := trim(replace(new.nombre, '...', ''));

  -- CÁLCULO DE PRECIO SIN DESCUENTO
  if coalesce(new.descuento_liverpool, 0) > 0 and new.descuento_liverpool < 100 then
    new.precio_sin_descuento := round(new.precio_unitario / (1 - (new.descuento_liverpool::numeric / 100)), 2);
  else
    new.precio_sin_descuento := new.precio_unitario;
  end if;

  if new.clasificado = true then
    if new.regla_clasificacion is null then
      new.regla_clasificacion := 'preclasificado';
    end if;
    return new;
  end if;

  -- CLASIFICACIÓN: lo que no pasa ningún filtro es Externa
  select d.marca, d.regla into v_marca, v_regla
    from public.clasificar_marca_item_detalle(new.id, new.nombre, new.sku, new.origen_entrada, new.precio_unitario, new.precio_sin_descuento) d;

  new.marca_tipo := coalesce(v_marca, 'Externa');
  new.regla_clasificacion := case when v_marca is null then 'sin_coincidencia' else v_regla end;
  new.clasificado := true;
  return new;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clasificar_ticket_item() from public, anon, authenticated, service_role;
grant execute on function public.clasificar_ticket_item() to public;
grant execute on function public.clasificar_ticket_item() to anon;
grant execute on function public.clasificar_ticket_item() to authenticated;
grant execute on function public.clasificar_ticket_item() to service_role;
