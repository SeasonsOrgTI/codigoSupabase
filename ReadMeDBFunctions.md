# Funciones de la base de datos (esquema `public`)

Exportadas de Supabase el 27 de noviembre de 2026: **86 funciones**, una por archivo en `funciones/`, y todas juntas en `funciones/TODAS_LAS_FUNCIONES.sql`.

## Qué trae cada archivo

- La definición exacta (`CREATE OR REPLACE FUNCTION ...`), tal como está en producción.
- Los permisos de ejecución de hoy, escritos como `revoke` y `grant`: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales. Así, al restaurar, quedan igual de protegidas.
- Cada archivo empieza con `set check_function_bodies = false`, así que se pueden aplicar **en cualquier orden**, aunque la función se refiera a tablas que todavía no existen.

## Cómo restaurarlas

En un proyecto de Supabase (donde ya existen los roles `anon`, `authenticated` y `service_role`): pega el contenido de `TODAS_LAS_FUNCIONES.sql` en el SQL Editor y ejecútalo, o aplica los archivos uno por uno. Se probó aplicando los 86 en una base vacía: se crearon todos, sin errores. Las funciones **no** traen sus tablas, vistas, disparadores ni índices: esas piezas van aparte (ver el capítulo 3 de la documentación técnica).

## Llaves y datos sensibles

Antes de generar estos archivos se buscaron llaves de Supabase (`sb_secret_`, `sb_publishable_`, JWT), de Google (`AIza`), `Bearer`, direcciones con `?key=`, asignaciones literales de contraseñas o secretos y cadenas largas aleatorias. **No se encontró ninguna**; `REPORTE_DE_LLAVES.txt` lo deja asentado. Las menciones a «password» son solo el nombre de la columna `cambiar_password` y etiquetas de la bitácora. Para volver a generar y limpiar: `python3 scripts/csv_a_archivos.py funciones.csv`, que reemplaza por «REDACTADO» cualquier llave que aparezca y no muestra su valor.

## Índice

| Función | Parámetros | Tipo | `security definer` | Quién puede ejecutarla | Archivo |
| --- | --- | --- | --- | --- | --- |
| `_actor_acceso` | `p_actor uuid` | función | sí | service_role | `funciones/_actor_acceso.sql` |
| `_cat_clave` | `t text` | función | no | service_role | `funciones/_cat_clave.sql` |
| `_cat_fecha` | `t text` | función | no | service_role | `funciones/_cat_fecha.sql` |
| `_cat_nombre` | `t text` | función | no | service_role | `funciones/_cat_nombre.sql` |
| `_clave_producto` | `p_sku text, p_nombre text` | función | no | service_role | `funciones/_clave_producto.sql` |
| `_clientes_base` | `p_todas boolean, p_zonas bigint[]` | función | sí | service_role | `funciones/_clientes_base.sql` |
| `_correo_valido` | `c text` | función | no | service_role | `funciones/_correo_valido.sql` |
| `_perfil_alcance` | `p_id uuid` | función | sí | service_role | `funciones/_perfil_alcance.sql` |
| `_productos_resumen` | `p_cliente bigint` | función | sí | service_role | `funciones/_productos_resumen.sql` |
| `_puede_tocar` | `p_actor uuid, p_objetivo uuid` | función | sí | service_role | `funciones/_puede_tocar.sql` |
| `_seg_ids_o_sin_ok` | `v jsonb` | función | no | service_role | `funciones/_seg_ids_o_sin_ok.sql` |
| `_seg_ids_ok` | `v jsonb` | función | no | service_role | `funciones/_seg_ids_ok.sql` |
| `_seg_textos_ok` | `v jsonb` | función | no | service_role | `funciones/_seg_textos_ok.sql` |
| `_segmento_predicado` | `p_reglas jsonb, p_modo text` | función | no | service_role | `funciones/_segmento_predicado.sql` |
| `_validar_asignacion` | `p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[]` | función | sí | service_role | `funciones/_validar_asignacion.sql` |
| `_ventas_base` | `p_todas boolean, p_zonas bigint[]` | función | no | service_role | `funciones/_ventas_base.sql` |
| `_vis_fecha` | `t text` | función | no | service_role | `funciones/_vis_fecha.sql` |
| `_vis_hora` | `t text` | función | no | service_role | `funciones/_vis_hora.sql` |
| `bitacora_accesos_inmutable` | (ninguno) | disparador | no | anon, authenticated, public, service_role | `funciones/bitacora_accesos_inmutable.sql` |
| `bitacora_listar` | `p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer` | función | sí | service_role | `funciones/bitacora_listar.sql` |
| `catalogos_listar` | `p_actor uuid` | función | sí | service_role | `funciones/catalogos_listar.sql` |
| `clasificar_marca_item` | `p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric` | función | no | anon, authenticated, public, service_role | `funciones/clasificar_marca_item.sql` |
| `clasificar_marca_item_detalle` | `p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric` | función | no | anon, authenticated, public, service_role | `funciones/clasificar_marca_item_detalle.sql` |
| `clasificar_ticket_item` | (ninguno) | disparador | no | anon, authenticated, public, service_role | `funciones/clasificar_ticket_item.sql` |
| `cliente_compras` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/cliente_compras.sql` |
| `cliente_perfil` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/cliente_perfil.sql` |
| `clientes_exportacion_registrar` | `p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb` | función | sí | service_role | `funciones/clientes_exportacion_registrar.sql` |
| `clientes_exportar_detalle` | `p_actor uuid, p_ids bigint[]` | función | sí | service_role | `funciones/clientes_exportar_detalle.sql` |
| `clientes_listar` | `p_actor uuid` | función | sí | service_role | `funciones/clientes_listar.sql` |
| `crear_perfil_sin_acceso` | (ninguno) | disparador | sí | anon, authenticated, public, service_role | `funciones/crear_perfil_sin_acceso.sql` |
| `dashboard_pdv_guardar_metas` | `p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone` | función | sí | service_role | `funciones/dashboard_pdv_guardar_metas.sql` |
| `fn_puente_kapso_crudos` | (ninguno) | disparador | no | anon, authenticated, public, service_role | `funciones/fn_puente_kapso_crudos.sql` |
| `guardar_extraccion_tickets` | `payload jsonb` | función | no | anon, authenticated, public, service_role | `funciones/guardar_extraccion_tickets.sql` |
| `liberar_mensajes_atorados` | `p_minutos integer` | función | sí | service_role | `funciones/liberar_mensajes_atorados.sql` |
| `mensajes_reintentar` | `p_actor uuid, p_ids bigint[]` | función | sí | service_role | `funciones/mensajes_reintentar.sql` |
| `nombres_equivalentes` | `a text, b text` | función | no | anon, authenticated, public, service_role | `funciones/nombres_equivalentes.sql` |
| `obtener_acceso` | `p_usuario uuid` | función | sí | service_role | `funciones/obtener_acceso.sql` |
| `obtener_telefonos_listos` | (ninguno) | función | no | anon, authenticated, public, service_role | `funciones/obtener_telefonos_listos.sql` |
| `password_cambiada` | `p_usuario uuid` | función | sí | service_role | `funciones/password_cambiada.sql` |
| `promovendedora_crear` | `p_actor uuid, p_nombre text, p_telefono text, p_zona_id bigint, p_supervisora_id bigint, p_sucursales bigint[]` | función | sí | service_role | `funciones/promovendedora_crear.sql` |
| `promovendedora_editar` | `p_actor uuid, p_id text, p_cambios jsonb` | función | sí | service_role | `funciones/promovendedora_editar.sql` |
| `promovendedora_perfil` | `p_actor uuid, p_id text` | función | sí | service_role | `funciones/promovendedora_perfil.sql` |
| `promovendedora_resumen` | `p_actor uuid, p_id text, p_desde date, p_hasta date` | función | sí | service_role | `funciones/promovendedora_resumen.sql` |
| `promovendedoras_uso` | (ninguno) | función | sí | service_role | `funciones/promovendedoras_uso.sql` |
| `reclasificar_ticket_item` | `p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text` | función | sí | service_role | `funciones/reclasificar_ticket_item.sql` |
| `reclasificar_ticket_items` | `p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text` | función | sí | service_role | `funciones/reclasificar_ticket_items.sql` |
| `rls_auto_enable` | (ninguno) | función | sí | anon, authenticated, public, service_role | `funciones/rls_auto_enable.sql` |
| `rol_crear` | `p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[]` | función | sí | service_role | `funciones/rol_crear.sql` |
| `rol_editar` | `p_actor uuid, p_rol_id uuid, p_cambios jsonb` | función | sí | service_role | `funciones/rol_editar.sql` |
| `rol_eliminar` | `p_actor uuid, p_rol_id uuid` | función | sí | service_role | `funciones/rol_eliminar.sql` |
| `segmento_crear` | `p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb` | función | sí | service_role | `funciones/segmento_crear.sql` |
| `segmento_detalle` | `p_actor uuid, p_id bigint, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text` | función | sí | service_role | `funciones/segmento_detalle.sql` |
| `segmento_editar` | `p_actor uuid, p_id bigint, p_cambios jsonb` | función | sí | service_role | `funciones/segmento_editar.sql` |
| `segmento_eliminar` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/segmento_eliminar.sql` |
| `segmento_evaluar` | `p_actor uuid, p_reglas jsonb, p_modo text, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text` | función | sí | service_role | `funciones/segmento_evaluar.sql` |
| `segmento_exportar` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/segmento_exportar.sql` |
| `segmentos_catalogo` | `p_actor uuid` | función | sí | service_role | `funciones/segmentos_catalogo.sql` |
| `segmentos_listar` | `p_actor uuid` | función | sí | service_role | `funciones/segmentos_listar.sql` |
| `sellout_commit_sync` | `expected_rows integer` | función | sí | service_role | `funciones/sellout_commit_sync.sql` |
| `sellout_load_batch` | `payload jsonb` | función | sí | service_role | `funciones/sellout_load_batch.sql` |
| `sellout_prep_staging` | (ninguno) | función | sí | service_role | `funciones/sellout_prep_staging.sql` |
| `sucursal_crear` | `p_actor uuid, p_datos jsonb` | función | sí | service_role | `funciones/sucursal_crear.sql` |
| `sucursal_editar` | `p_actor uuid, p_id bigint, p_cambios jsonb` | función | sí | service_role | `funciones/sucursal_editar.sql` |
| `sucursal_eliminar` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/sucursal_eliminar.sql` |
| `ticket_calendario_decision` | `p_promovendedora text, p_creado_el timestamp with time zone` | función | sí | service_role | `funciones/ticket_calendario_decision.sql` |
| `ticket_clasificar_sucursal` | `p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text` | función | sí | service_role | `funciones/ticket_clasificar_sucursal.sql` |
| `ticket_item_bitacora_inmutable` | (ninguno) | disparador | no | anon, authenticated, public, service_role | `funciones/ticket_item_bitacora_inmutable.sql` |
| `ticket_reevaluar_calendario` | `p_promovendedora text, p_fecha date` | función | sí | service_role | `funciones/ticket_reevaluar_calendario.sql` |
| `ticket_sucursal_bitacora_inmutable` | (ninguno) | disparador | no | anon, authenticated, public, service_role | `funciones/ticket_sucursal_bitacora_inmutable.sql` |
| `ticket_sucursales_opciones` | `p_ticket_id bigint` | función | sí | service_role | `funciones/ticket_sucursales_opciones.sql` |
| `tickets_trigger_calendario` | (ninguno) | disparador | sí | service_role | `funciones/tickets_trigger_calendario.sql` |
| `usuario_alta` | `p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[]` | función | sí | service_role | `funciones/usuario_alta.sql` |
| `usuario_editar` | `p_actor uuid, p_objetivo uuid, p_cambios jsonb` | función | sí | service_role | `funciones/usuario_editar.sql` |
| `usuario_password_restablecida` | `p_actor uuid, p_objetivo uuid` | función | sí | service_role | `funciones/usuario_password_restablecida.sql` |
| `usuario_puede_gestionar` | `p_actor uuid, p_objetivo uuid` | función | sí | service_role | `funciones/usuario_puede_gestionar.sql` |
| `usuario_validar_asignacion` | `p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[]` | función | sí | service_role | `funciones/usuario_validar_asignacion.sql` |
| `ventas_listar` | `p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean` | función | sí | service_role | `funciones/ventas_listar.sql` |
| `ventas_opciones` | `p_actor uuid` | función | sí | service_role | `funciones/ventas_opciones.sql` |
| `visita_crear` | `p_actor uuid, p_promovendedora text, p_sucursal bigint, p_fechas date[], p_inicio time without time zone, p_fin time without time zone, p_nota text` | función | sí | service_role | `funciones/visita_crear.sql` |
| `visita_editar` | `p_actor uuid, p_id bigint, p_cambios jsonb` | función | sí | service_role | `funciones/visita_editar.sql` |
| `visita_eliminar` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/visita_eliminar.sql` |
| `visitas_listar` | `p_actor uuid, p_id text, p_desde date, p_hasta date` | función | sí | service_role | `funciones/visitas_listar.sql` |
| `visitas_trigger_reevaluar` | (ninguno) | disparador | sí | service_role | `funciones/visitas_trigger_reevaluar.sql` |
| `zona_crear` | `p_actor uuid, p_nombre text` | función | sí | service_role | `funciones/zona_crear.sql` |
| `zona_editar` | `p_actor uuid, p_id bigint, p_nombre text` | función | sí | service_role | `funciones/zona_editar.sql` |
| `zona_eliminar` | `p_actor uuid, p_id bigint` | función | sí | service_role | `funciones/zona_eliminar.sql` |

## Atención: 12 funciones ejecutables por la llave pública

Estas funciones las puede ejecutar la llave pública (`anon`) además de `service_role`. Son las que el script 19 debía cerrar y no se aplicó. Ver el riesgo 3 del capítulo 5 de la documentación técnica.

- `bitacora_accesos_inmutable` (anon, authenticated, public, service_role)
- `clasificar_marca_item` (anon, authenticated, public, service_role)
- `clasificar_marca_item_detalle` (anon, authenticated, public, service_role)
- `clasificar_ticket_item` (anon, authenticated, public, service_role)
- `crear_perfil_sin_acceso` (anon, authenticated, public, service_role)
- `fn_puente_kapso_crudos` (anon, authenticated, public, service_role)
- `guardar_extraccion_tickets` (anon, authenticated, public, service_role)
- `nombres_equivalentes` (anon, authenticated, public, service_role)
- `obtener_telefonos_listos` (anon, authenticated, public, service_role)
- `rls_auto_enable` (anon, authenticated, public, service_role)
- `ticket_item_bitacora_inmutable` (anon, authenticated, public, service_role)
- `ticket_sucursal_bitacora_inmutable` (anon, authenticated, public, service_role)
