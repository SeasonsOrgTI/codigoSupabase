-- ============================================================================
-- DISPARADORES (TRIGGERS) · base de datos de producción · exportados de Supabase el 27 de noviembre de 2026 · 11 disparadores
--
-- Se pueden correr varias veces: cada uno empieza borrando el anterior (drop trigger if exists).
-- Requisitos: que ya existan las tablas y las funciones (carpeta funciones/). Los nombres de tablas y funciones van con su esquema completo.
-- El primero vive en auth.users (el esquema de usuarios de Supabase); los demás, en public.
-- ============================================================================

-- auth.users · al_crear_usuario_auth
-- Da un perfil con el rol «Sin acceso» a cada usuario nuevo que se crea en Supabase Auth.
drop trigger if exists al_crear_usuario_auth on auth.users;
CREATE TRIGGER al_crear_usuario_auth AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.crear_perfil_sin_acceso();

-- public.auditoria_kapso_mensajes · tr_nuevo_mensaje_kapso
-- Pasa a la cola (mensajes_crudos) los mensajes entrantes de promovendedoras activas. La función ignora las ACTUALIZACIONES: solo copia al insertar.
drop trigger if exists tr_nuevo_mensaje_kapso on public.auditoria_kapso_mensajes;
CREATE TRIGGER tr_nuevo_mensaje_kapso AFTER INSERT OR UPDATE ON public.auditoria_kapso_mensajes FOR EACH ROW EXECUTE FUNCTION public.fn_puente_kapso_crudos();

-- public.bitacora_accesos · bitacora_accesos_inmutable
-- Impide editar o borrar filas de la bitácora de accesos.
drop trigger if exists bitacora_accesos_inmutable on public.bitacora_accesos;
CREATE TRIGGER bitacora_accesos_inmutable BEFORE DELETE OR UPDATE ON public.bitacora_accesos FOR EACH ROW EXECUTE FUNCTION public.bitacora_accesos_inmutable();

-- public.bitacora_accesos · bitacora_accesos_inmutable_truncate
-- Impide vaciar (truncate) la bitácora de accesos.
drop trigger if exists bitacora_accesos_inmutable_truncate on public.bitacora_accesos;
CREATE TRIGGER bitacora_accesos_inmutable_truncate BEFORE TRUNCATE ON public.bitacora_accesos FOR EACH STATEMENT EXECUTE FUNCTION public.bitacora_accesos_inmutable();

-- public.promovendedora_visitas · tr_visita_reevaluar_tickets
-- Al crear, editar o borrar una visita, reevalúa la sucursal de los tickets que dependían del calendario.
drop trigger if exists tr_visita_reevaluar_tickets on public.promovendedora_visitas;
CREATE TRIGGER tr_visita_reevaluar_tickets AFTER INSERT OR DELETE OR UPDATE ON public.promovendedora_visitas FOR EACH ROW EXECUTE FUNCTION public.visitas_trigger_reevaluar();

-- public.ticket_item · trigger_clasificar_item_insert
-- Clasifica cada artículo nuevo como Seasons o Externa antes de insertarlo.
drop trigger if exists trigger_clasificar_item_insert on public.ticket_item;
CREATE TRIGGER trigger_clasificar_item_insert BEFORE INSERT ON public.ticket_item FOR EACH ROW EXECUTE FUNCTION public.clasificar_ticket_item();

-- public.ticket_item_bitacora · ticket_item_bitacora_inmutable
-- Impide editar o borrar filas de la bitácora de reclasificaciones.
drop trigger if exists ticket_item_bitacora_inmutable on public.ticket_item_bitacora;
CREATE TRIGGER ticket_item_bitacora_inmutable BEFORE DELETE OR UPDATE ON public.ticket_item_bitacora FOR EACH ROW EXECUTE FUNCTION public.ticket_item_bitacora_inmutable();

-- public.ticket_item_bitacora · ticket_item_bitacora_inmutable_truncate
-- Impide vaciar la bitácora de reclasificaciones.
drop trigger if exists ticket_item_bitacora_inmutable_truncate on public.ticket_item_bitacora;
CREATE TRIGGER ticket_item_bitacora_inmutable_truncate BEFORE TRUNCATE ON public.ticket_item_bitacora FOR EACH STATEMENT EXECUTE FUNCTION public.ticket_item_bitacora_inmutable();

-- public.ticket_sucursal_bitacora · ticket_sucursal_bitacora_inmutable
-- Impide editar o borrar filas de la bitácora de sucursal del ticket.
drop trigger if exists ticket_sucursal_bitacora_inmutable on public.ticket_sucursal_bitacora;
CREATE TRIGGER ticket_sucursal_bitacora_inmutable BEFORE DELETE OR UPDATE ON public.ticket_sucursal_bitacora FOR EACH ROW EXECUTE FUNCTION public.ticket_sucursal_bitacora_inmutable();

-- public.ticket_sucursal_bitacora · ticket_sucursal_bitacora_inmutable_truncate
-- Impide vaciar la bitácora de sucursal del ticket.
drop trigger if exists ticket_sucursal_bitacora_inmutable_truncate on public.ticket_sucursal_bitacora;
CREATE TRIGGER ticket_sucursal_bitacora_inmutable_truncate BEFORE TRUNCATE ON public.ticket_sucursal_bitacora FOR EACH STATEMENT EXECUTE FUNCTION public.ticket_sucursal_bitacora_inmutable();

-- public.tickets · tr_ticket_nuevo_calendario
-- Decide la sucursal de un ticket nuevo según el calendario de visitas. Se puede apagar: alter table public.tickets disable trigger tr_ticket_nuevo_calendario;
drop trigger if exists tr_ticket_nuevo_calendario on public.tickets;
CREATE TRIGGER tr_ticket_nuevo_calendario BEFORE INSERT ON public.tickets FOR EACH ROW EXECUTE FUNCTION public.tickets_trigger_calendario();
