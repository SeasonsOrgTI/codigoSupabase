# Edge Functions de Supabase

Cuatro funciones en Deno que mueven los mensajes de WhatsApp hasta convertirlos en tickets y cargan el sell-out de Liverpool. Las despierta `pg_cron`; el código desplegado vive en Supabase (Edge Functions) y debe guardarse aquí como `supabase/functions/<nombre>/index.ts`.

## Cómo encajan

```text
Kapso ──(cada 2 min)──▶ sincronizador-kapso ──▶ auditoria_kapso_mensajes
                                                      │ disparador tr_nuevo_mensaje_kapso (solo al insertar)
                                                      ▼
                                              mensajes_crudos  (cola, estado «pendiente»)
                                                      │
orquestador-tickets ──(cada 2 min)──▶ procesador-tickets ──▶ Gemini ──▶ guardar_extraccion_tickets ──▶ tickets
                                                                                                        y ticket_item

Google Drive (CSV) ──(lunes 11:00 UTC)──▶ sync-sellout ──▶ sellout_liverpool
```

## Las funciones

| Función | La llama | Qué hace | Tablas y funciones SQL que usa |
| --- | --- | --- | --- |
| `sincronizador-kapso` | pg_cron, trabajo 11, cada 2 minutos | Lee la API de Kapso de 100 en 100 (hasta 30 páginas) y guarda los mensajes de los últimos 7 días | `auditoria_kapso_mensajes` (upsert por `wamid`) |
| `orquestador-tickets` | pg_cron, trabajo 10, cada 2 minutos | Pide los teléfonos con mensajes pendientes y llama al procesador de cada uno, todos a la vez | `obtener_telefonos_listos` |
| `procesador-tickets` | el orquestador, con `{ telefono }` | Toma **todos** los pendientes de ese teléfono como un solo lote, sube las fotos, pide a Gemini los registros (modelos `gemini-3.5-flash-lite`, y si falla `gemini-3.8-flash`, 50 s de límite cada uno), valida con Zod y guarda | `mensajes_crudos`, bucket `tickets`, `cat_productos_tienda`, `promovendedora_sucursal`, `guardar_extraccion_tickets` |
| `sync-sellout` | pg_cron, trabajo 12, lunes 11:00 UTC | Descarga el CSV de Google Drive, lo carga por lotes de 5,000 filas y confirma. Es una carga **completa**: reemplaza la tabla | `sellout_prep_staging`, `sellout_load_batch`, `sellout_commit_sync`, `sellout_liverpool_staging`, `sellout_sync_logs` |

Si el procesador falla, suma un intento al mensaje y guarda el motivo en `ultimo_error`; al tercer fallo queda en `dlq` y solo se reintenta desde la pantalla Auditoría de mensajes.

## Variables de entorno (Supabase → Edge Functions → Secrets)

| Variable | La usa | Nota |
| --- | --- | --- |
| `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` | todas | Las entrega Supabase |
| `KAPSO_API_KEY` | `sincronizador-kapso` | |
| `GEMINI_API_KEY` | `procesador-tickets` | Hoy viaja en la dirección (`?key=`) |
| `SYNC_SELLOUT` | nadie | Existe, pero `sync-sellout` compara el encabezado `x-sync-secret` con un texto fijo escrito en su código |

Nunca se guardan llaves en este repositorio.

## Bajar, cambiar y desplegar (con la CLI; no se probó en este proyecto)

```bash
npx supabase login
npx supabase link --project-ref <project-ref>
npx supabase functions download sincronizador-kapso   # y lo mismo con las otras tres
npx supabase functions deploy <nombre>                # o editar en el panel: Edge Functions → la función → Code → Deploy
```

Antes de cambiar una función, copia su código actual: no hay otra copia de lo desplegado.

## Cómo revisar que corren

```sql
select j.jobid, j.jobname, r.status, r.start_time, left(r.return_message, 100) as mensaje
  from cron.job_run_details r join cron.job j on j.jobid = r.jobid order by r.start_time desc limit 15;

select created_at, status, rows_processed, error_message from public.sellout_sync_logs order by created_at desc limit 10;
```

«succeeded» solo dice que se envió la solicitud; si la función falló por dentro, se ve en los registros de la función en el panel.

## Pendientes conocidos

- **«Verify JWT»:** se desconoce si está activado y es probable que no, porque los trabajos llaman con una llave nueva (`sb_secret_…`) que no es un JWT. Si está apagado, las cuatro funciones quedan sin otra barrera. Darles un encabezado secreto propio, leído de una variable de entorno.
- **Llave de servicio en texto plano** dentro del comando de los tres trabajos de `pg_cron`: rotarla y guardarla en Vault.
- **El orquestador no llama a `liberar_mensajes_atorados`:** un mensaje atorado en `en_proceso` no se libera solo.
- **Fotos sin ticket:** el procesador manda todas las fotos del lote juntas a Gemini y crea un ticket por cada registro que este devuelve; si devuelve menos registros que fotos, las demás quedan procesadas sin ticket.
- **Sell-out:** la carga reemplaza todo con lo que traiga el archivo (un CSV incompleto dejaría la tabla con menos filas), y el enlace de descarga está escrito en el código.
