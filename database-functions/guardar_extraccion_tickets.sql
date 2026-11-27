set check_function_bodies = false;

-- public.guardar_extraccion_tickets(payload jsonb)
CREATE OR REPLACE FUNCTION public.guardar_extraccion_tickets(payload jsonb)
 RETURNS void
 LANGUAGE plpgsql
AS $function$
DECLARE
  registro jsonb;
  v_idx integer;
  item jsonb;
  v_cliente_id bigint;
  v_ticket_id bigint;
  v_promovendedora_id varchar;
  v_telefono_input varchar := payload->>'promovendedora_id';
  v_mensajes_ids integer[] := ARRAY(SELECT jsonb_array_elements_text(payload->'mensajes_ids')::integer);
  v_url_imagen text;
  v_msg_id integer;
  v_fecha timestamptz;
  -- NUEVO: fechas de los mensajes del lote. El procesador le asigna a cada registro la foto del mismo lugar (1.ª foto → 1.er registro…), así que la fecha de cada
  -- registro es la del mensaje de SU foto. Si un registro no tiene foto (viene del texto), se usa la del primer mensaje del lote.
  v_fechas_img timestamptz[] := ARRAY(
    SELECT m.created_at FROM public.mensajes_crudos m
    WHERE m.id = ANY (v_mensajes_ids) AND COALESCE(m.url_imagen, '') <> ''
    ORDER BY m.created_at, m.id
  );
  v_fecha_primer_msg timestamptz := (SELECT min(m.created_at) FROM public.mensajes_crudos m WHERE m.id = ANY (v_mensajes_ids));
BEGIN
  -- Resolver ID real de la promovendedora
  SELECT id INTO v_promovendedora_id
  FROM public.promovendedoras
  WHERE id = v_telefono_input OR telefono = v_telefono_input
  LIMIT 1;

  IF v_promovendedora_id IS NULL THEN
    v_promovendedora_id := v_telefono_input;
  END IF;

  FOR registro, v_idx IN SELECT r.value, r.ordinality::integer FROM jsonb_array_elements(payload->'registros') WITH ORDINALITY AS r(value, ordinality)
  LOOP
    v_cliente_id := NULL;
    v_ticket_id := NULL;
    v_url_imagen := registro->>'url_imagen';
    -- NUEVO: la fecha del registro es la de su mensaje (nunca en el futuro). Si el mensaje no se encuentra, la de ahora, como antes.
    v_fecha := LEAST(COALESCE(v_fechas_img[v_idx], v_fecha_primer_msg, now()), now());

    -- 1. Upsert de Cliente (Mantiene tu lógica original)
    IF registro->'cliente_data'->>'telefono' IS NOT NULL OR registro->'cliente_data'->>'nombre' IS NOT NULL THEN
      INSERT INTO public.clientes (
        nombre, 
        telefono, 
        correo, 
        codigo_postal, 
        colonia, 
        promovendedora_registro_id,
        creado_el
      )
      VALUES (
        COALESCE(registro->'cliente_data'->>'nombre', 'Desconocido'),
        registro->'cliente_data'->>'telefono',
        registro->'cliente_data'->>'correo',
        registro->'cliente_data'->>'codigo_postal',
        registro->'cliente_data'->>'colonia',
        v_promovendedora_id,
        v_fecha
      )
      ON CONFLICT (telefono) DO UPDATE 
      SET nombre = COALESCE(EXCLUDED.nombre, public.clientes.nombre), 
          correo = COALESCE(EXCLUDED.correo, public.clientes.correo),
          codigo_postal = COALESCE(EXCLUDED.codigo_postal, public.clientes.codigo_postal),
          colonia = COALESCE(EXCLUDED.colonia, public.clientes.colonia)
      RETURNING id INTO v_cliente_id;
    END IF;

    -- 2. Vincular foto a ticket previo en texto si llegó diferida (Tu lógica original intacta)
    IF v_cliente_id IS NOT NULL AND v_url_imagen IS NOT NULL THEN
      SELECT id INTO v_ticket_id
      FROM public.tickets
      WHERE cliente_id = v_cliente_id
        AND promovendedora_id = v_promovendedora_id
        AND url_imagen IS NULL
        -- ANTES: creado_el > NOW() - 2 horas. Ahora se mide contra la fecha del mensaje de la foto (±2 h), para que siga uniendo bien cuando el procesamiento se retrasa
        -- y para que reprocesar un mensaje viejo no le pegue su foto a un ticket de otro día.
        AND creado_el > (v_fecha - INTERVAL '2 hours')
        AND creado_el <= (v_fecha + INTERVAL '2 hours')
      ORDER BY creado_el DESC
      LIMIT 1;
    END IF;

    IF v_ticket_id IS NOT NULL THEN
      UPDATE public.tickets SET url_imagen = v_url_imagen WHERE id = v_ticket_id;
    ELSE
      
      -- 3. NUEVO: Inserción de Ticket con el campo sucursal_id numérico
      INSERT INTO public.tickets (promovendedora_id, cliente_id, sucursal_id, monto_total, url_imagen, creado_el)
      VALUES (
        v_promovendedora_id,
        v_cliente_id,
        (registro->'ticket_data'->>'sucursal_id')::bigint, -- <-- Ajuste aquí
        COALESCE((registro->'ticket_data'->>'monto_total')::numeric, 0.0),
        v_url_imagen,
        v_fecha -- NUEVO: la fecha del mensaje, no la del procesamiento
      )
      RETURNING id INTO v_ticket_id;

      -- 4. NUEVO: Inserción de Items incluyendo el SKU 
      IF jsonb_array_length(registro->'ticket_data'->'items') > 0 THEN
        FOR item IN SELECT * FROM jsonb_array_elements(registro->'ticket_data'->'items')
        LOOP
          INSERT INTO public.ticket_item (
            ticket_id, 
            nombre, 
            sku,             -- <-- Ajuste aquí
            cantidad,        -- <-- Ajuste aquí
            precio_unitario, -- <-- Ajuste aquí
            precio_total
          )
          VALUES (
            v_ticket_id, 
            item->>'nombre', 
            item->>'sku',    -- <-- Ajuste aquí
            COALESCE((item->>'cantidad')::int, 1),
            COALESCE((item->>'precio_unitario')::numeric, (item->>'precio_total')::numeric),
            COALESCE((item->>'precio_total')::numeric, 0.0)
          );
        END LOOP;
      END IF;
    END IF;
  END LOOP;

  -- 5. Marcar los mensajes crudos como procesados (Mantiene tu array)
  IF array_length(v_mensajes_ids, 1) > 0 THEN
    FOREACH v_msg_id IN ARRAY v_mensajes_ids
    LOOP
        UPDATE public.mensajes_crudos
        SET status = 'procesado'
        WHERE id = v_msg_id;
    END LOOP;
  END IF;

END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.guardar_extraccion_tickets(payload jsonb) from public, anon, authenticated, service_role;
grant execute on function public.guardar_extraccion_tickets(payload jsonb) to public;
grant execute on function public.guardar_extraccion_tickets(payload jsonb) to anon;
grant execute on function public.guardar_extraccion_tickets(payload jsonb) to authenticated;
grant execute on function public.guardar_extraccion_tickets(payload jsonb) to service_role;
