set check_function_bodies = false;

-- public.fn_puente_kapso_crudos()
CREATE OR REPLACE FUNCTION public.fn_puente_kapso_crudos()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
  v_tipo character varying;
  v_contenido text;
  v_telefono character varying;
BEGIN
  -- NUEVA REGLA: Si el Trigger fue disparado por un UPDATE ignorarlo.
  IF TG_OP = 'UPDATE' THEN
     RETURN NEW;
  END IF;

  -- 1. Solo mensajes de entrada
  IF NEW.direccion != 'inbound' THEN
    RETURN NEW;
  END IF;

  v_telefono := RIGHT(NEW.sender, 10);

  -- 2. VALIDACIÓN DE SEGURIDAD
  IF NOT EXISTS (
    SELECT 1 FROM public.promovendedoras 
    WHERE telefono = v_telefono AND estatus = 'activa'
  ) THEN
    RETURN NEW;
  END IF;

  -- 3. Asignación de tipo de mensaje
  IF NEW.tiene_media = true OR NEW.media_url IS NOT NULL THEN
    v_tipo := 'imagen';
    v_contenido := COALESCE(NEW.caption_limpio, NEW.contenido);
  ELSE
    v_tipo := 'texto';
    v_contenido := NEW.contenido;
  END IF;

  -- 4. DEDUPLICACIÓN INTELIGENTE (Por contenido y link, no por tiempo general)
  IF EXISTS (
    SELECT 1 FROM public.mensajes_crudos 
    WHERE telefono_promovendedora = v_telefono 
      AND ABS(EXTRACT(EPOCH FROM created_at) - NEW.timestamp) < 60
      AND COALESCE(contenido, '') = COALESCE(v_contenido, '')
      AND COALESCE(url_imagen, '') = COALESCE(NEW.media_url, '')
  ) THEN
    RETURN NEW;
  END IF;

  -- 5. Inserción a la cola operativa
  INSERT INTO public.mensajes_crudos (
    telefono_promovendedora,
    tipo_mensaje,
    contenido,
    url_imagen,
    status,
    created_at
  ) VALUES (
    v_telefono,
    v_tipo,
    v_contenido,
    NEW.media_url,
    'pendiente',
    to_timestamp(NEW.timestamp)
  );

  RETURN NEW;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.fn_puente_kapso_crudos() from public, anon, authenticated, service_role;
grant execute on function public.fn_puente_kapso_crudos() to public;
grant execute on function public.fn_puente_kapso_crudos() to anon;
grant execute on function public.fn_puente_kapso_crudos() to authenticated;
grant execute on function public.fn_puente_kapso_crudos() to service_role;
