-- WARNING: This schema is for context only and is not meant to be run.
-- Table order and constraints may not be valid for execution.

CREATE TABLE public.sucursales (
  id bigint NOT NULL DEFAULT nextval('sucursales_id_seq'::regclass),
  nombre character varying NOT NULL UNIQUE,
  creado_el timestamp with time zone DEFAULT now(),
  cadena character varying,
  supervisora_id bigint,
  zona_id bigint,
  nombre_sellout text,
  codigo_postal character varying,
  CONSTRAINT sucursales_pkey PRIMARY KEY (id),
  CONSTRAINT fk_sucursales_supervisora FOREIGN KEY (supervisora_id) REFERENCES public.supervisoras(id),
  CONSTRAINT fk_sucursal_zona FOREIGN KEY (zona_id) REFERENCES public.zonas(id)
);
CREATE TABLE public.supervisoras (
  id bigint NOT NULL DEFAULT nextval('supervisoras_id_seq'::regclass),
  nombre character varying NOT NULL UNIQUE,
  correo character varying UNIQUE,
  estatus character varying DEFAULT 'activa'::character varying CHECK (estatus::text = ANY (ARRAY['activa'::character varying, 'inactiva'::character varying]::text[])),
  creado_el timestamp with time zone DEFAULT now(),
  zona_id bigint,
  CONSTRAINT supervisoras_pkey PRIMARY KEY (id),
  CONSTRAINT fk_supervisora_zona FOREIGN KEY (zona_id) REFERENCES public.zonas(id)
);
CREATE TABLE public.promovendedoras (
  id character varying NOT NULL,
  nombre character varying NOT NULL,
  telefono character varying UNIQUE,
  estatus character varying DEFAULT 'activa'::character varying CHECK (estatus::text = ANY (ARRAY['activa'::character varying, 'inactiva'::character varying]::text[])),
  supervisora_id bigint,
  creado_el timestamp with time zone DEFAULT now(),
  actualizado_el timestamp with time zone DEFAULT now(),
  zona_id bigint,
  CONSTRAINT promovendedoras_pkey PRIMARY KEY (id),
  CONSTRAINT promovendedoras_supervisora_id_fkey FOREIGN KEY (supervisora_id) REFERENCES public.supervisoras(id),
  CONSTRAINT fk_promovendedora_zona FOREIGN KEY (zona_id) REFERENCES public.zonas(id)
);
CREATE TABLE public.productos_catalogo (
  sku character varying NOT NULL,
  nombre_homologado character varying NOT NULL,
  categoria character varying,
  creado_el timestamp with time zone DEFAULT now(),
  CONSTRAINT productos_catalogo_pkey PRIMARY KEY (sku)
);
CREATE TABLE public.clientes (
  id bigint NOT NULL DEFAULT nextval('clientes_id_seq'::regclass),
  nombre character varying,
  telefono character varying UNIQUE,
  promovendedora_registro_id character varying NOT NULL,
  creado_el timestamp with time zone DEFAULT now(),
  correo character varying,
  codigo_postal character varying,
  nombre_ticket text,
  colonia character varying,
  CONSTRAINT clientes_pkey PRIMARY KEY (id),
  CONSTRAINT clientes_promovendedora_registro_id_fkey FOREIGN KEY (promovendedora_registro_id) REFERENCES public.promovendedoras(id)
);
CREATE TABLE public.tickets (
  id bigint NOT NULL DEFAULT nextval('tickets_id_seq'::regclass),
  promovendedora_id character varying NOT NULL,
  cliente_id bigint,
  monto_total numeric NOT NULL DEFAULT 0.00 CHECK (monto_total >= 0::numeric),
  url_imagen text,
  creado_el timestamp with time zone DEFAULT now(),
  meses_sin_intereses character varying,
  sucursal_id bigint,
  total_articulos integer DEFAULT 0,
  sucursal_secundaria_id bigint,
  sucursal_origen text CHECK (sucursal_origen IS NULL OR (sucursal_origen = ANY (ARRAY['manual'::text, 'calendario'::text, 'procesador'::text]))),
  sucursal_clasificada_por uuid,
  sucursal_clasificada_el timestamp with time zone,
  sucursal_procesador_id bigint,
  CONSTRAINT tickets_pkey PRIMARY KEY (id),
  CONSTRAINT tickets_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clientes(id),
  CONSTRAINT tickets_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id),
  CONSTRAINT fk_tickets_sucursal FOREIGN KEY (sucursal_id) REFERENCES public.sucursales(id),
  CONSTRAINT fk_tickets_sucursal_secundaria FOREIGN KEY (sucursal_secundaria_id) REFERENCES public.sucursales(id)
);
CREATE TABLE public.ticket_item (
  id bigint NOT NULL DEFAULT nextval('ticket_item_id_seq'::regclass),
  ticket_id bigint NOT NULL,
  nombre character varying NOT NULL,
  sku character varying,
  cantidad integer NOT NULL DEFAULT 1 CHECK (cantidad > 0),
  precio_unitario numeric NOT NULL DEFAULT 0.00 CHECK (precio_unitario >= 0::numeric),
  precio_total numeric NOT NULL DEFAULT 0.00 CHECK (precio_total >= 0::numeric),
  creado_el timestamp with time zone DEFAULT now(),
  clasificado boolean NOT NULL DEFAULT false,
  marca_tipo character varying,
  total_articulos_ticket integer DEFAULT 0,
  origen_entrada character varying DEFAULT 'Solo Texto'::character varying,
  descuento_liverpool integer DEFAULT 0,
  precio_sin_descuento numeric DEFAULT 0.00,
  clasificacion_manual boolean NOT NULL DEFAULT false,
  regla_clasificacion text,
  CONSTRAINT ticket_item_pkey PRIMARY KEY (id),
  CONSTRAINT ticket_item_ticket_id_fkey FOREIGN KEY (ticket_id) REFERENCES public.tickets(id)
);
CREATE TABLE public.mensajes_crudos (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  telefono_promovendedora character varying NOT NULL,
  tipo_mensaje character varying NOT NULL CHECK (tipo_mensaje::text = ANY (ARRAY['texto'::character varying, 'imagen'::character varying, 'imagen_y_texto'::character varying]::text[])),
  contenido text,
  url_imagen text,
  status character varying DEFAULT 'pendiente'::character varying,
  created_at timestamp with time zone DEFAULT now(),
  intentos_fallidos integer DEFAULT 0,
  ultimo_error text,
  en_proceso_desde timestamp with time zone,
  CONSTRAINT mensajes_crudos_pkey PRIMARY KEY (id)
);
CREATE TABLE public.cat_productos_tienda (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  sku character varying NOT NULL,
  nombre_producto character varying NOT NULL,
  cadena character varying NOT NULL DEFAULT 'Liverpool'::character varying,
  categoria character varying,
  creado_el timestamp with time zone DEFAULT now(),
  codigo_barras character varying,
  precio_publico numeric,
  estatus character varying DEFAULT 'Activo'::character varying,
  CONSTRAINT cat_productos_tienda_pkey PRIMARY KEY (id)
);
CREATE TABLE public.promovendedora_sucursal (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  promovendedora_id character varying NOT NULL,
  sucursal_id bigint NOT NULL,
  creado_el timestamp with time zone DEFAULT now(),
  estatus character varying DEFAULT 'activa'::character varying,
  actualizado_el timestamp with time zone DEFAULT now(),
  CONSTRAINT promovendedora_sucursal_pkey PRIMARY KEY (id),
  CONSTRAINT fk_p_s_promovendedora FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id),
  CONSTRAINT fk_p_s_sucursal FOREIGN KEY (sucursal_id) REFERENCES public.sucursales(id)
);
CREATE TABLE public.zonas (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  creado_el timestamp with time zone DEFAULT now(),
  actualizado_el timestamp with time zone DEFAULT now(),
  CONSTRAINT zonas_pkey PRIMARY KEY (id)
);
CREATE TABLE public.auditoria_kapso_mensajes (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  wamid character varying NOT NULL UNIQUE,
  timestamp bigint NOT NULL,
  tipo character varying,
  sender character varying,
  receiver character varying,
  direccion character varying,
  estatus character varying,
  contenido text,
  tiene_media boolean DEFAULT false,
  raw_message jsonb NOT NULL,
  creado_el timestamp with time zone DEFAULT now(),
  contact_name character varying,
  conversation_id character varying,
  phone_number_id character varying,
  media_url text,
  caption_limpio text,
  CONSTRAINT auditoria_kapso_mensajes_pkey PRIMARY KEY (id)
);
CREATE TABLE public.sellout_liverpool (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  semana_retail text,
  fecha text NOT NULL,
  anio smallint,
  mes smallint,
  dia smallint,
  tienda text NOT NULL,
  zona text,
  modelo text NOT NULL,
  producto text,
  piezas integer DEFAULT 0,
  margen_comercial numeric DEFAULT 0,
  venta_bruta numeric DEFAULT 0,
  rebaja numeric DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT sellout_liverpool_pkey PRIMARY KEY (id)
);
CREATE TABLE public.perfiles_supervisores (
  id uuid NOT NULL,
  email character varying NOT NULL,
  zona_asignada character varying,
  rol character varying DEFAULT 'supervisor'::character varying,
  nombre text,
  CONSTRAINT perfiles_supervisores_pkey PRIMARY KEY (id),
  CONSTRAINT perfiles_supervisores_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id)
);
CREATE TABLE public.catalogo_liverpool (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  sku character varying NOT NULL,
  nombre_producto character varying NOT NULL,
  cadena character varying NOT NULL DEFAULT 'Liverpool'::character varying,
  categoria character varying,
  creado_el timestamp with time zone DEFAULT now(),
  codigo_barras character varying,
  precio_publico numeric,
  estatus character varying DEFAULT 'Activo'::character varying,
  CONSTRAINT catalogo_liverpool_pkey PRIMARY KEY (id)
);
CREATE TABLE public.catalogo_maestro (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  sku character varying NOT NULL,
  nombre_producto character varying NOT NULL,
  cadena character varying NOT NULL DEFAULT 'Seasons RETAIL'::character varying,
  categoria character varying,
  creado_el timestamp with time zone DEFAULT now(),
  codigo_barras character varying,
  precio_publico numeric,
  estatus character varying DEFAULT 'Activo'::character varying,
  CONSTRAINT catalogo_maestro_pkey PRIMARY KEY (id)
);
CREATE TABLE public.catalogo_sellout (
  modelo character varying NOT NULL,
  producto character varying,
  precios_historicos ARRAY DEFAULT '{}'::numeric[],
  creado_el timestamp with time zone DEFAULT now(),
  precios_historicos_con_iva ARRAY DEFAULT '{}'::numeric[],
  CONSTRAINT catalogo_sellout_pkey PRIMARY KEY (modelo)
);
CREATE TABLE public.metas_mes (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  tipo text NOT NULL DEFAULT 'ingreso'::text CHECK (tipo = ANY (ARRAY['ingreso'::text, 'piezas'::text])),
  promovendedora_id character varying NOT NULL,
  supervisora_id bigint,
  anio integer NOT NULL,
  mes integer NOT NULL,
  semana_iso_inicio integer NOT NULL,
  semana_iso_fin integer NOT NULL,
  fecha_inicio date NOT NULL,
  fecha_fin date NOT NULL,
  monto numeric NOT NULL CHECK (monto >= 0::numeric),
  creado_el timestamp with time zone DEFAULT now(),
  actualizado_el timestamp with time zone DEFAULT now(),
  actualizado_por uuid,
  CONSTRAINT metas_mes_pkey PRIMARY KEY (id),
  CONSTRAINT metas_mes_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id),
  CONSTRAINT metas_mes_supervisora_id_fkey FOREIGN KEY (supervisora_id) REFERENCES public.supervisoras(id),
  CONSTRAINT metas_mes_actualizado_por_fkey FOREIGN KEY (actualizado_por) REFERENCES public.perfiles(id)
);
CREATE TABLE public.metas_semana (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  meta_mes_id bigint,
  tipo text NOT NULL DEFAULT 'ingreso'::text CHECK (tipo = ANY (ARRAY['ingreso'::text, 'piezas'::text])),
  promovendedora_id character varying NOT NULL,
  anio_iso integer NOT NULL,
  semana_iso integer NOT NULL,
  semana_inicio date NOT NULL,
  semana_fin date NOT NULL,
  monto numeric NOT NULL CHECK (monto >= 0::numeric),
  creado_el timestamp with time zone DEFAULT now(),
  actualizado_el timestamp with time zone DEFAULT now(),
  CONSTRAINT metas_semana_pkey PRIMARY KEY (id),
  CONSTRAINT metas_semana_meta_mes_id_fkey FOREIGN KEY (meta_mes_id) REFERENCES public.metas_mes(id),
  CONSTRAINT metas_semana_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id)
);
CREATE TABLE public.metas_dia (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  meta_semana_id bigint,
  tipo text NOT NULL DEFAULT 'ingreso'::text CHECK (tipo = ANY (ARRAY['ingreso'::text, 'piezas'::text])),
  promovendedora_id character varying NOT NULL,
  fecha date NOT NULL,
  monto numeric NOT NULL CHECK (monto >= 0::numeric),
  creado_el timestamp with time zone DEFAULT now(),
  actualizado_el timestamp with time zone DEFAULT now(),
  CONSTRAINT metas_dia_pkey PRIMARY KEY (id),
  CONSTRAINT metas_dia_meta_semana_id_fkey FOREIGN KEY (meta_semana_id) REFERENCES public.metas_semana(id),
  CONSTRAINT metas_dia_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id)
);
CREATE TABLE public.metas_bitacora (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  fecha_hora timestamp with time zone DEFAULT now(),
  usuario_id uuid,
  rol text,
  accion text CHECK (accion = ANY (ARRAY['crear'::text, 'modificar'::text, 'borrar'::text])),
  tipo_meta text,
  promovendedora_id character varying,
  periodo text,
  nivel text CHECK (nivel = ANY (ARRAY['mes'::text, 'semana'::text, 'dia'::text])),
  clave date,
  valor_anterior numeric,
  valor_nuevo numeric,
  detalle text,
  origen text,
  CONSTRAINT metas_bitacora_pkey PRIMARY KEY (id),
  CONSTRAINT metas_bitacora_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.perfiles(id),
  CONSTRAINT metas_bitacora_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id)
);
CREATE TABLE public.sellout_liverpool_staging (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  semana_retail text,
  fecha text NOT NULL,
  anio smallint,
  mes smallint,
  dia smallint,
  tienda text NOT NULL,
  zona text,
  modelo text NOT NULL,
  producto text,
  piezas integer DEFAULT 0,
  margen_comercial numeric DEFAULT 0,
  venta_bruta numeric DEFAULT 0,
  rebaja numeric DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT sellout_liverpool_staging_pkey PRIMARY KEY (id)
);
CREATE TABLE public.sellout_sync_logs (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  status text,
  rows_processed integer,
  error_message text,
  CONSTRAINT sellout_sync_logs_pkey PRIMARY KEY (id)
);
CREATE TABLE public.ticket_item_bitacora (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  ticket_item_id bigint NOT NULL,
  ticket_id bigint NOT NULL,
  nombre_item character varying,
  sku character varying,
  tipo_cambio text NOT NULL CHECK (tipo_cambio = ANY (ARRAY['sin_clasificar_a_seasons'::text, 'sin_clasificar_a_externa'::text, 'externa_a_seasons'::text, 'seasons_a_externa'::text])),
  valor_anterior character varying,
  valor_nuevo character varying NOT NULL,
  usuario_id uuid NOT NULL,
  usuario_email text,
  usuario_nombre text,
  usuario_rol text,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT ticket_item_bitacora_pkey PRIMARY KEY (id)
);
CREATE TABLE public.ticket_item_respaldo_pendientes (
  id bigint,
  marca_tipo character varying,
  clasificado boolean,
  clasificacion_manual boolean,
  respaldado_el timestamp with time zone
);
CREATE TABLE public.permisos (
  clave text NOT NULL,
  modulo text NOT NULL,
  etiqueta text NOT NULL,
  accion text NOT NULL CHECK (accion = ANY (ARRAY['ver'::text, 'editar'::text, 'exportar'::text, 'especial'::text])),
  orden integer NOT NULL,
  CONSTRAINT permisos_pkey PRIMARY KEY (clave)
);
CREATE TABLE public.roles (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  nombre text NOT NULL,
  descripcion text,
  es_sistema boolean NOT NULL DEFAULT false,
  creado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT roles_pkey PRIMARY KEY (id),
  CONSTRAINT roles_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.rol_permisos (
  rol_id uuid NOT NULL,
  permiso_clave text NOT NULL,
  CONSTRAINT rol_permisos_pkey PRIMARY KEY (rol_id, permiso_clave),
  CONSTRAINT rol_permisos_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES public.roles(id),
  CONSTRAINT rol_permisos_permiso_clave_fkey FOREIGN KEY (permiso_clave) REFERENCES public.permisos(clave)
);
CREATE TABLE public.perfiles (
  id uuid NOT NULL,
  email character varying NOT NULL,
  nombre text,
  rol_id uuid NOT NULL,
  activo boolean NOT NULL DEFAULT true,
  todas_las_zonas boolean NOT NULL DEFAULT false,
  cambiar_password boolean NOT NULL DEFAULT false,
  origen text NOT NULL DEFAULT 'panel'::text CHECK (origen = ANY (ARRAY['panel'::text, 'automatico'::text, 'migracion'::text])),
  creado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT perfiles_pkey PRIMARY KEY (id),
  CONSTRAINT perfiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id),
  CONSTRAINT perfiles_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES public.roles(id),
  CONSTRAINT perfiles_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.usuario_zonas (
  usuario_id uuid NOT NULL,
  zona_id bigint NOT NULL,
  CONSTRAINT usuario_zonas_pkey PRIMARY KEY (usuario_id, zona_id),
  CONSTRAINT usuario_zonas_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.perfiles(id),
  CONSTRAINT usuario_zonas_zona_id_fkey FOREIGN KEY (zona_id) REFERENCES public.zonas(id)
);
CREATE TABLE public.bitacora_accesos (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actor_id uuid,
  actor_nombre text,
  actor_email text,
  accion text NOT NULL,
  objetivo_tipo text NOT NULL CHECK (objetivo_tipo = ANY (ARRAY['usuario'::text, 'rol'::text, 'promovendedora'::text, 'zona'::text, 'sucursal'::text, 'categoria'::text, 'rango_precio'::text, 'cliente'::text, 'segmento'::text])),
  objetivo_id text,
  objetivo_nombre text,
  detalle jsonb,
  CONSTRAINT bitacora_accesos_pkey PRIMARY KEY (id)
);
CREATE TABLE public.promovendedora_visitas (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  promovendedora_id character varying NOT NULL,
  sucursal_id bigint NOT NULL,
  fecha date NOT NULL,
  hora_inicio time without time zone NOT NULL,
  hora_fin time without time zone NOT NULL,
  nota text CHECK (nota IS NULL OR char_length(nota) <= 200),
  creado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT promovendedora_visitas_pkey PRIMARY KEY (id),
  CONSTRAINT promovendedora_visitas_promovendedora_id_fkey FOREIGN KEY (promovendedora_id) REFERENCES public.promovendedoras(id),
  CONSTRAINT promovendedora_visitas_sucursal_id_fkey FOREIGN KEY (sucursal_id) REFERENCES public.sucursales(id),
  CONSTRAINT promovendedora_visitas_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.categorias_producto (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre text NOT NULL CHECK (char_length(nombre) >= 2 AND char_length(nombre) <= 60),
  color text NOT NULL DEFAULT '#014196'::text CHECK (color ~ '^#[0-9A-Fa-f]{6}$'::text),
  creado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT categorias_producto_pkey PRIMARY KEY (id),
  CONSTRAINT categorias_producto_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.producto_categoria (
  clave text NOT NULL,
  categoria_id bigint NOT NULL,
  asignado_por uuid,
  asignado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT producto_categoria_pkey PRIMARY KEY (clave, categoria_id),
  CONSTRAINT producto_categoria_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES public.categorias_producto(id),
  CONSTRAINT producto_categoria_asignado_por_fkey FOREIGN KEY (asignado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.rangos_precio (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre text NOT NULL CHECK (char_length(nombre) >= 2 AND char_length(nombre) <= 60),
  minimo numeric NOT NULL CHECK (minimo >= 0::numeric),
  maximo numeric,
  color text NOT NULL DEFAULT '#7C3AED'::text CHECK (color ~ '^#[0-9A-Fa-f]{6}$'::text),
  creado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT rangos_precio_pkey PRIMARY KEY (id),
  CONSTRAINT rangos_precio_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.segmentos_cliente (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre text NOT NULL CHECK (char_length(nombre) >= 2 AND char_length(nombre) <= 80),
  descripcion text CHECK (descripcion IS NULL OR char_length(descripcion) <= 300),
  modo text NOT NULL DEFAULT 'todas'::text CHECK (modo = ANY (ARRAY['todas'::text, 'alguna'::text])),
  reglas jsonb NOT NULL CHECK (jsonb_typeof(reglas) = 'array'::text AND jsonb_array_length(reglas) >= 1 AND jsonb_array_length(reglas) <= 15),
  creado_por uuid,
  actualizado_por uuid,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  actualizado_el timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT segmentos_cliente_pkey PRIMARY KEY (id),
  CONSTRAINT segmentos_cliente_creado_por_fkey FOREIGN KEY (creado_por) REFERENCES auth.users(id),
  CONSTRAINT segmentos_cliente_actualizado_por_fkey FOREIGN KEY (actualizado_por) REFERENCES auth.users(id)
);
CREATE TABLE public.ticket_sucursal_bitacora (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  ticket_id bigint NOT NULL,
  promovendedora_id character varying,
  tipo_cambio text NOT NULL CHECK (tipo_cambio = ANY (ARRAY['cambio'::text, 'confirmacion'::text, 'sin_clasificar'::text, 'calendario'::text, 'calendario_sin_visita'::text])),
  sucursal_anterior_id bigint,
  sucursal_anterior_nombre text,
  sucursal_secundaria_anterior_id bigint,
  sucursal_secundaria_anterior_nombre text,
  origen_anterior text,
  sucursal_nueva_id bigint,
  sucursal_nueva_nombre text,
  usuario_id uuid,
  usuario_email text,
  usuario_nombre text,
  usuario_rol text,
  creado_el timestamp with time zone NOT NULL DEFAULT now(),
  motivo text,
  CONSTRAINT ticket_sucursal_bitacora_pkey PRIMARY KEY (id)
);