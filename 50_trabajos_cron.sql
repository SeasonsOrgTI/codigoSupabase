-- ============================================================================
-- TRABAJOS PROGRAMADOS (pg_cron) · base de datos de producción · exportados de Supabase el 27 de noviembre de 2026 · 3 trabajos
--
-- Despiertan a las Edge Functions con una llamada HTTP. Los horarios de pg_cron son en UTC (las 11:00 UTC son las 5:00 a. m. en la Ciudad de México).
--
-- ANTES DE CORRERLO, reemplaza estos tres marcadores (con buscar y reemplazar):
--   <PROJECT_REF>           la referencia del proyecto de Supabase (la de la dirección https://<PROJECT_REF>.supabase.co)
--   <LLAVE_DE_SERVICIO>     la llave de servicio. NUNCA se guarda en el repositorio: sale del gestor de contraseñas
--   <SECRETO_SYNC_SELLOUT>  el texto fijo que sync-sellout compara con el encabezado x-sync-secret (está escrito en el código de esa función)
--
-- Se puede correr varias veces: cron.schedule con un nombre que ya existe ACTUALIZA ese trabajo en lugar de crear otro.
-- Para ver, pausar o borrar:  select * from cron.job;   select cron.alter_job(10, active := false);   select cron.unschedule('orquestar-tickets-v4');
--
-- Sobre el repositorio: este archivo no lleva llaves ni la referencia del proyecto. Si «Verify JWT» está desactivado en las funciones (se sospecha que sí),
-- conocer la dirección de una función basta para llamarla: no subas al repositorio la versión con la referencia ya reemplazada.
-- ============================================================================

-- trabajo 10 · cada 2 minutos · reparte los mensajes pendientes al procesador de tickets
select cron.schedule('orquestar-tickets-v4', '*/2 * * * *', '
  SELECT net.http_post(
    url:=''https://<PROJECT_REF>.supabase.co/functions/v1/orquestador-tickets'',
    headers:=''{"Authorization": "Bearer <LLAVE_DE_SERVICIO>"}''::jsonb
  )
  ');

-- trabajo 11 · cada 2 minutos · trae los mensajes de WhatsApp de Kapso
select cron.schedule('sincronizar-auditoria-kapso', '*/2 * * * *', '
  SELECT net.http_post(
    url:=''https://<PROJECT_REF>.supabase.co/functions/v1/sincronizador-kapso'',
    headers:=''{"Authorization": "Bearer <LLAVE_DE_SERVICIO>"}''::jsonb
  )
  ');

-- trabajo 12 · lunes 11:00 UTC · carga completa del sell-out de Liverpool
select cron.schedule('sincronizacion_semanal_sellout', '0 11 * * 1', '
  SELECT net.http_post(
      url := ''https://<PROJECT_REF>.supabase.co/functions/v1/sync-sellout'',
      headers := jsonb_build_object(
          ''Content-Type'', ''application/json'',
          ''Authorization'', ''Bearer <LLAVE_DE_SERVICIO>'',
          ''x-sync-secret'', ''<SECRETO_SYNC_SELLOUT>''
      ),
      timeout_milliseconds := 60000
  );
  ');

-- ============================================================================
-- ALTERNATIVA RECOMENDADA (no es lo que hay hoy): que la llave no vaya escrita en el trabajo, sino guardada en Vault.
--   1) Una sola vez:   select vault.create_secret('<LLAVE_DE_SERVICIO>', 'llave_servicio');
--   2) En cada trabajo, cambiar la cabecera por:
--        headers := jsonb_build_object(''Authorization'', ''Bearer '' || (select decrypted_secret from vault.decrypted_secrets where name = ''llave_servicio''))
--   3) Con eso, este archivo ya no necesita el marcador <LLAVE_DE_SERVICIO> y rotar la llave es cambiar un solo secreto.
-- ============================================================================
