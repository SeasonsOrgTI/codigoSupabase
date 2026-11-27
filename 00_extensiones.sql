-- ============================================================================
-- EXTENSIONES · base de datos de producción · exportadas de Supabase el 27 de noviembre de 2026
--
-- Hay que activarlas ANTES de restaurar el esquema, las funciones y los trabajos programados.
-- Lo más seguro es activarlas desde el panel (Database → Extensions): Supabase elige el esquema correcto de cada una. Este archivo sirve de lista y de guion.
-- La versión la fija Supabase; no se pide aquí.
--
--   extensión            versión   para qué se usa
--   pg_cron              1.6.4     programa las Edge Functions (trabajos de 50_trabajos_cron.sql)
--   pg_net               0.20.4    hace las llamadas HTTP de esos trabajos (net.http_post)
--   supabase_vault       0.3.1     guarda secretos cifrados. Hoy está instalada pero SIN secretos guardados
--   pgcrypto             1.3       funciones de cifrado y uuid
--   uuid-ossp            1.1       generación de uuid
--   pg_stat_statements   1.11      estadísticas de consultas (la activa Supabase por omisión)
--   plpgsql              1.0       lenguaje de las funciones (viene siempre)
-- ============================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;
create extension if not exists supabase_vault;
create extension if not exists pgcrypto;
create extension if not exists "uuid-ossp";
create extension if not exists pg_stat_statements;
