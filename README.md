# Base de datos (Supabase)

Lo necesario para reconstruir la base de datos de producción. Los números del nombre de cada archivo marcan el **orden de restauración**.

| Archivo | Qué es |
| --- | --- |
| `00_extensiones.sql` | Extensiones que hay que activar primero (`pg_cron`, `pg_net`, `supabase_vault`…) |
| `10_esquema.sql` | Tablas, índices y políticas (de `pg_dump --schema-only`) |
| `20_funciones/` | Las 86 funciones, una por archivo, con sus permisos |
| `30_vistas.sql` | Las 2 vistas |
| `40_disparadores.sql` | Los 11 disparadores |
| `50_trabajos_cron.sql` | Los 3 trabajos programados que despiertan a las Edge Functions |

## Qué NO está aquí (y por qué)

- **Los datos y las fotos.** Contienen datos personales de clientes: se guardan en un lugar privado, nunca en el repositorio.
- **Las llaves y secretos.** `50_trabajos_cron.sql` lleva marcadores (`<LLAVE_DE_SERVICIO>`…); los valores salen de un gestor de contraseñas. Los secretos de las Edge Functions (`GEMINI_API_KEY`, `KAPSO_API_KEY`, `SYNC_SELLOUT`) tampoco se pueden exportar de Supabase.
- **La configuración de paneles** (Authentication, Kapso, Google Cloud): está descrita en la documentación técnica.

## Al restaurar

1. Activa las extensiones y corre los archivos en orden (el esquema que traiga funciones, vistas o disparadores puede repetirse con los archivos de aquí: todos son repetibles).
2. Reemplaza los marcadores de `50_trabajos_cron.sql` antes de correrlo.
3. Restaura los datos con los disparadores apagados (`SET session_replication_role = replica;`): si no, reclasificarían artículos, reasignarían sucursales y duplicarían mensajes en la cola.
4. Compara las filas de cada tabla con los conteos que se guardaron al hacer el respaldo.
