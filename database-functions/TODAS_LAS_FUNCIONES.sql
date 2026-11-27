set check_function_bodies = false;

-- public._actor_acceso(p_actor uuid)
CREATE OR REPLACE FUNCTION public._actor_acceso(p_actor uuid)
 RETURNS TABLE(activo boolean, nombre text, email text, rol_id uuid, permisos text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.activo,
         coalesce(nullif(btrim(p.nombre), ''), p.email::text),
         p.email::text,
         p.rol_id,
         coalesce((select array_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '{}'::text[])
    from public.perfiles p
   where p.id = p_actor;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._actor_acceso(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public._actor_acceso(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public._cat_clave(t text)
CREATE OR REPLACE FUNCTION public._cat_clave(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$ select lower(regexp_replace(btrim(coalesce(t, '')), '\s+', ' ', 'g')) $function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._cat_clave(t text) from public, anon, authenticated, service_role;
grant execute on function public._cat_clave(t text) to service_role;


set check_function_bodies = false;

-- public._cat_fecha(t text)
CREATE OR REPLACE FUNCTION public._cat_fecha(t text)
 RETURNS date
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  if t is null or t !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return null; end if;
  return t::date;
exception when others then return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._cat_fecha(t text) from public, anon, authenticated, service_role;
grant execute on function public._cat_fecha(t text) to service_role;


set check_function_bodies = false;

-- public._cat_nombre(t text)
CREATE OR REPLACE FUNCTION public._cat_nombre(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select nullif(regexp_replace(btrim(coalesce(t, '')), '\s+', ' ', 'g'), '');
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._cat_nombre(t text) from public, anon, authenticated, service_role;
grant execute on function public._cat_nombre(t text) to service_role;


set check_function_bodies = false;

-- public._clave_producto(p_sku text, p_nombre text)
CREATE OR REPLACE FUNCTION public._clave_producto(p_sku text, p_nombre text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when nullif(btrim(coalesce(p_sku, '')), '') is not null then 'sku:' || upper(btrim(p_sku))
              else 'nombre:' || lower(regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g')) end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._clave_producto(p_sku text, p_nombre text) from public, anon, authenticated, service_role;
grant execute on function public._clave_producto(p_sku text, p_nombre text) to service_role;


set check_function_bodies = false;

-- public._clientes_base(p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._clientes_base(p_todas boolean, p_zonas bigint[])
 RETURNS TABLE(id bigint, nombre text, telefono text, correo text, codigo_postal text, colonia text, colonia_n text, creado_el timestamp with time zone, registro_dia date, zona_id bigint, zona text, promo text, compras bigint, monto numeric, ticket_promedio numeric, primera date, ultima date, sucursal_ids bigint[], cadenas_n text[], sucursal_fav text, n_seasons bigint, n_externos bigint, con_msi boolean, con_desc boolean, correo_valido boolean, tiene_tel boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select cl.id, cl.nombre::text, cl.telefono::text, cl.correo::text, cl.codigo_postal::text, cl.colonia::text, nullif(lower(btrim(cl.colonia)), ''), cl.creado_el,
         (cl.creado_el at time zone 'America/Mexico_City')::date, p.zona_id, z.nombre::text, p.nombre::text,
         coalesce(m.compras, 0), coalesce(m.monto, 0), case when m.compras > 0 then round(m.monto / m.compras, 2) end, m.primera, m.ultima,
         coalesce(m.sucs, '{}'::bigint[]), coalesce(m.cadenas, '{}'::text[]), f.nombre::text,
         coalesce(it.n_s, 0), coalesce(it.n_e, 0), coalesce(m.con_msi, false), coalesce(it.con_desc, false),
         public._correo_valido(cl.correo), coalesce(cl.telefono ~ '[0-9]', false)
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
    left join (
      select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto,
             min((t.creado_el at time zone 'America/Mexico_City')::date) as primera, max((t.creado_el at time zone 'America/Mexico_City')::date) as ultima,
             array_agg(distinct t.sucursal_id) filter (where t.sucursal_id is not null) as sucs,
             array_agg(distinct lower(btrim(s.cadena))) filter (where nullif(btrim(s.cadena), '') is not null) as cadenas,
             bool_or(nullif(btrim(t.meses_sin_intereses), '') ~ '[1-9]') as con_msi
        from public.tickets t left join public.sucursales s on s.id = t.sucursal_id
       where t.cliente_id is not null group by t.cliente_id
    ) m on m.cliente_id = cl.id
    left join (
      select distinct on (q.cliente_id) q.cliente_id, q.nombre
        from (select t.cliente_id, s.nombre, count(*) as n, sum(t.monto_total) as mt
                from public.tickets t join public.sucursales s on s.id = t.sucursal_id
               where t.cliente_id is not null group by t.cliente_id, s.id, s.nombre) q
       order by q.cliente_id, q.n desc, q.mt desc, q.nombre
    ) f on f.cliente_id = cl.id
    left join (
      select t.cliente_id,
             count(*) filter (where lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons') as n_s,
             count(*) filter (where nullif(btrim(ti.marca_tipo), '') is not null and lower(btrim(ti.marca_tipo)) <> 'seasons') as n_e,
             bool_or(coalesce(ti.descuento_liverpool, 0) > 0) as con_desc
        from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
       where t.cliente_id is not null group by t.cliente_id
    ) it on it.cliente_id = cl.id
   where p_todas or (p.zona_id is not null and p.zona_id = any (p_zonas));
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._clientes_base(p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._clientes_base(p_todas boolean, p_zonas bigint[]) to service_role;


set check_function_bodies = false;

-- public._correo_valido(c text)
CREATE OR REPLACE FUNCTION public._correo_valido(c text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select nullif(btrim(c), '') is not null
     and char_length(btrim(c)) <= 254
     and btrim(c) !~ '\s'
     and btrim(c) ~* '^[A-Za-z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*\.[A-Za-z]{2,}$'
     and btrim(c) !~ '\.\.'
     and btrim(c) !~ '^\.'
     and split_part(btrim(c), '@', 1) !~ '\.$';
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._correo_valido(c text) from public, anon, authenticated, service_role;
grant execute on function public._correo_valido(c text) to service_role;


set check_function_bodies = false;

-- public._perfil_alcance(p_id uuid)
CREATE OR REPLACE FUNCTION public._perfil_alcance(p_id uuid)
 RETURNS TABLE(activo boolean, nombre text, email text, rol_id uuid, permisos text[], todas boolean, zonas bigint[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.activo,
         coalesce(nullif(btrim(p.nombre), ''), p.email::text),
         p.email::text,
         p.rol_id,
         coalesce((select array_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '{}'::text[]),
         p.todas_las_zonas,
         coalesce((select array_agg(uz.zona_id order by uz.zona_id) from public.usuario_zonas uz where uz.usuario_id = p.id), '{}'::bigint[])
    from public.perfiles p
   where p.id = p_id;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._perfil_alcance(p_id uuid) from public, anon, authenticated, service_role;
grant execute on function public._perfil_alcance(p_id uuid) to service_role;


set check_function_bodies = false;

-- public._productos_resumen(p_cliente bigint)
CREATE OR REPLACE FUNCTION public._productos_resumen(p_cliente bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('productos', coalesce(jsonb_agg(jsonb_build_object('nombre', b.nombre, 'piezas', b.piezas) order by b.rn) filter (where b.rn <= 3), '[]'::jsonb), 'total', coalesce(max(b.rn), 0))
    from (select a.nombre, a.piezas, row_number() over (order by a.ultima desc, a.nombre) as rn
            from (select (array_agg(ti.nombre order by t.creado_el desc))[1] as nombre, sum(ti.cantidad) as piezas, max(t.creado_el) as ultima
                    from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
                   where t.cliente_id = p_cliente group by lower(regexp_replace(btrim(ti.nombre), '\s+', ' ', 'g'))) a) b;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._productos_resumen(p_cliente bigint) from public, anon, authenticated, service_role;
grant execute on function public._productos_resumen(p_cliente bigint) to service_role;


set check_function_bodies = false;

-- public._puede_tocar(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public._puede_tocar(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  t record;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public._perfil_alcance(p_objetivo);
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if p_actor = p_objetivo then return jsonb_build_object('ok', false, 'error', 'usuario_propio'); end if;
  if not (t.permisos <@ a.permisos) or not (a.todas or (not t.todas and t.zonas <@ a.zonas)) then
    return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_usuario');
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._puede_tocar(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public._puede_tocar(p_actor uuid, p_objetivo uuid) to service_role;


set check_function_bodies = false;

-- public._seg_ids_o_sin_ok(v jsonb)
CREATE OR REPLACE FUNCTION public._seg_ids_o_sin_ok(v jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_typeof(v) = 'array' and jsonb_array_length(v) <= 50
     and not exists (select 1 from jsonb_array_elements(v) e where not ((jsonb_typeof(e) = 'number' and (e #>> '{}') ~ '^[0-9]{1,15}$') or (jsonb_typeof(e) = 'string' and (e #>> '{}') = 'sin')));
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._seg_ids_o_sin_ok(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public._seg_ids_o_sin_ok(v jsonb) to service_role;


set check_function_bodies = false;

-- public._seg_ids_ok(v jsonb)
CREATE OR REPLACE FUNCTION public._seg_ids_ok(v jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_typeof(v) = 'array' and jsonb_array_length(v) between 1 and 200
     and not exists (select 1 from jsonb_array_elements(v) e where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]{1,15}$');
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._seg_ids_ok(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public._seg_ids_ok(v jsonb) to service_role;


set check_function_bodies = false;

-- public._seg_textos_ok(v jsonb)
CREATE OR REPLACE FUNCTION public._seg_textos_ok(v jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_typeof(v) = 'array' and jsonb_array_length(v) between 1 and 200
     and not exists (select 1 from jsonb_array_elements(v) e where jsonb_typeof(e) <> 'string' or char_length(btrim(e #>> '{}')) not between 1 and 100);
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._seg_textos_ok(v jsonb) from public, anon, authenticated, service_role;
grant execute on function public._seg_textos_ok(v jsonb) to service_role;


set check_function_bodies = false;

-- public._segmento_predicado(p_reglas jsonb, p_modo text)
CREATE OR REPLACE FUNCTION public._segmento_predicado(p_reglas jsonb, p_modo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  hoy constant text := '(timezone(''America/Mexico_City'', now()))::date';
  n integer; i integer; r jsonb; campo text; op text; v jsonb; piezas text[] := '{}'; p text; col text;
  ids bigint[]; txt text[]; x numeric; y numeric; d1 date; d2 date; dias integer;
begin
  if p_modo is null or p_modo not in ('todas', 'alguna') then return jsonb_build_object('ok', false, 'error', 'modo_invalido'); end if;
  if p_reglas is null or jsonb_typeof(p_reglas) <> 'array' then return jsonb_build_object('ok', false, 'error', 'reglas_invalidas'); end if;
  n := jsonb_array_length(p_reglas);
  if n > 15 then return jsonb_build_object('ok', false, 'error', 'demasiadas_reglas'); end if;

  for i in 0 .. n - 1 loop
    r := p_reglas -> i; p := null;
    if jsonb_typeof(r) <> 'object' then return jsonb_build_object('ok', false, 'error', 'regla_invalida', 'indice', i); end if;
    campo := r ->> 'campo'; op := r ->> 'op'; v := r -> 'valor';

    if campo in ('zona', 'sucursal') then
      if op in ('en', 'no_en') and public._seg_ids_ok(v) then
        ids := array(select (e #>> '{}')::bigint from jsonb_array_elements(v) e);
        if campo = 'zona' then
          p := case op when 'en' then format('b.zona_id = any (%L::bigint[])', ids) else format('(b.zona_id is null or b.zona_id <> all (%L::bigint[]))', ids) end;
        else
          p := case op when 'en' then format('b.sucursal_ids && %L::bigint[]', ids) else format('not (b.sucursal_ids && %L::bigint[])', ids) end;
        end if;
      end if;

    elsif campo in ('cadena', 'colonia', 'codigo_postal') then
      if op in ('en', 'no_en') and public._seg_textos_ok(v) then
        txt := array(select lower(btrim(e #>> '{}')) from jsonb_array_elements(v) e);
        if campo = 'cadena' then
          p := case op when 'en' then format('b.cadenas_n && %L::text[]', txt) else format('not (b.cadenas_n && %L::text[])', txt) end;
        elsif campo = 'colonia' then
          p := case op when 'en' then format('b.colonia_n = any (%L::text[])', txt) else format('(b.colonia_n is null or b.colonia_n <> all (%L::text[]))', txt) end;
        else
          p := case op when 'en' then format('lower(btrim(b.codigo_postal)) = any (%L::text[])', txt)
                       else format('(nullif(btrim(b.codigo_postal), '''') is null or lower(btrim(b.codigo_postal)) <> all (%L::text[]))', txt) end;
        end if;
      end if;

    elsif campo in ('registro', 'ultima_compra', 'primera_compra') then
      col := case campo when 'registro' then 'b.registro_dia' when 'ultima_compra' then 'b.ultima' else 'b.primera' end;
      if op in ('en_ultimos_dias', 'hace_mas_de_dias') then
        if jsonb_typeof(v) = 'number' and (v #>> '{}') ~ '^[0-9]{1,4}$' then
          dias := (v #>> '{}')::integer;
          if dias <= 3650 then p := case op when 'en_ultimos_dias' then format('%s >= %s - %s', col, hoy, dias) else format('%s < %s - %s', col, hoy, dias) end; end if;
        end if;
      elsif op = 'entre' then
        if jsonb_typeof(v) = 'array' and jsonb_array_length(v) = 2 and jsonb_typeof(v -> 0) = 'string' and jsonb_typeof(v -> 1) = 'string' then
          d1 := public._cat_fecha(v ->> 0); d2 := public._cat_fecha(v ->> 1);
          if d1 is not null and d2 is not null and d1 <= d2 then p := format('%s between %L::date and %L::date', col, d1, d2); end if;
        end if;
      end if;

    elsif campo in ('compras', 'total_gastado', 'ticket_promedio') then
      col := case campo when 'compras' then 'b.compras' when 'total_gastado' then 'b.monto' else 'b.ticket_promedio' end;
      if op in ('>=', '<=', '=') then
        if jsonb_typeof(v) = 'number' then
          x := (v #>> '{}')::numeric;
          if x between 0 and 1000000000 then p := format('%s %s %L::numeric', col, op, x); end if;
        end if;
      elsif op = 'entre' then
        if jsonb_typeof(v) = 'array' and jsonb_array_length(v) = 2 and jsonb_typeof(v -> 0) = 'number' and jsonb_typeof(v -> 1) = 'number' then
          x := (v ->> 0)::numeric; y := (v ->> 1)::numeric;
          if x >= 0 and y >= x and y <= 1000000000 then p := format('%s between %L::numeric and %L::numeric', col, x, y); end if;
        end if;
      end if;

    elsif campo = 'marca' then
      if op = 'es' and jsonb_typeof(v) = 'string' then
        p := case v #>> '{}' when 'compra_seasons' then 'b.n_seasons > 0' when 'solo_seasons' then '(b.n_seasons > 0 and b.n_externos = 0)'
                              when 'solo_externas' then '(b.n_externos > 0 and b.n_seasons = 0)' when 'mixta' then '(b.n_seasons > 0 and b.n_externos > 0)' else null end;
      end if;

    elsif campo in ('msi', 'descuento') then
      if op in ('si', 'no') then p := case when op = 'si' then '' else 'not ' end || case campo when 'msi' then 'b.con_msi' else 'b.con_desc' end; end if;

    elsif campo in ('correo', 'telefono') then
      if op in ('tiene', 'no_tiene') then p := case when op = 'tiene' then '' else 'not ' end || case campo when 'correo' then 'b.correo_valido' else 'b.tiene_tel' end; end if;
    end if;

    if p is null then return jsonb_build_object('ok', false, 'error', 'regla_invalida', 'indice', i, 'campo', campo); end if;
    piezas := piezas || ('(' || p || ')');
  end loop;

  return jsonb_build_object('ok', true, 'sql', case when n = 0 then 'true' else array_to_string(piezas, case p_modo when 'todas' then ' and ' else ' or ' end) end);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._segmento_predicado(p_reglas jsonb, p_modo text) from public, anon, authenticated, service_role;
grant execute on function public._segmento_predicado(p_reglas jsonb, p_modo text) to service_role;


set check_function_bodies = false;

-- public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_perm_rol text[];
  v_malos    text[];
  v_zmalas   bigint[];
begin
  if p_rol_id is null or not exists (select 1 from public.roles where id = p_rol_id) then return jsonb_build_object('ok', false, 'error', 'rol_invalido'); end if;
  v_perm_rol := coalesce((select array_agg(permiso_clave) from public.rol_permisos where rol_id = p_rol_id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_perm_rol) x where not (x = any (p_perm_actor));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_rol', 'detalle', to_jsonb(v_malos)); end if;

  if p_todas then
    if not p_todas_actor then return jsonb_build_object('ok', false, 'error', 'sin_poder_zonas'); end if;
  else
    select array_agg(z) into v_zmalas from unnest(coalesce(p_zonas, '{}'::bigint[])) z where not exists (select 1 from public.zonas where id = z);
    if v_zmalas is not null then return jsonb_build_object('ok', false, 'error', 'zona_invalida', 'detalle', to_jsonb(v_zmalas)); end if;
    if not p_todas_actor then
      select array_agg(z) into v_zmalas from unnest(coalesce(p_zonas, '{}'::bigint[])) z where not (z = any (p_zonas_actor));
      if v_zmalas is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_zonas', 'detalle', to_jsonb(v_zmalas)); end if;
    end if;
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._validar_asignacion(p_perm_actor text[], p_todas_actor boolean, p_zonas_actor bigint[], p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;


set check_function_bodies = false;

-- public._ventas_base(p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public._ventas_base(p_todas boolean, p_zonas bigint[])
 RETURNS TABLE(id bigint, creado_el timestamp with time zone, monto_total numeric, url_imagen text, meses_sin_intereses character varying, promovendedora_id character varying, c_id bigint, c_nombre character varying, p_id character varying, p_nombre character varying, zp_id bigint, zp_nombre character varying, s1_id bigint, s1_nombre character varying, z1_id bigint, z1_nombre character varying, s2_id bigint, s2_nombre character varying, zona text, vendedor text, sucursales text, cliente text, piezas integer)
 LANGUAGE sql
 STABLE
AS $function$
  select t.id, t.creado_el, t.monto_total, t.url_imagen, t.meses_sin_intereses, t.promovendedora_id,
         c.id, c.nombre, p.id, p.nombre, zp.id, zp.nombre,
         s1.id, s1.nombre, z1.id, z1.nombre, s2.id, s2.nombre,
         coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada'),
         coalesce(nullif(p.nombre, ''), nullif(t.promovendedora_id, ''), 'Desconocido'),
         case when nullif(s1.nombre, '') is not null and nullif(s2.nombre, '') is not null then s1.nombre || ' / ' || s2.nombre
              when nullif(s1.nombre, '') is not null then s1.nombre
              when nullif(s2.nombre, '') is not null then s2.nombre
              else 'Sin sucursal asignada' end,
         coalesce(nullif(c.nombre, ''), 'General / Desconocido'),
         coalesce(it.piezas, 0)
    from public.tickets t
    left join public.promovendedoras p on p.id = t.promovendedora_id
    left join public.sucursales s1 on s1.id = t.sucursal_id
    left join public.sucursales s2 on s2.id = t.sucursal_secundaria_id
    left join public.clientes c on c.id = t.cliente_id
    left join public.zonas z1 on z1.id = s1.zona_id
    left join public.zonas zp on zp.id = p.zona_id
    left join lateral (select sum(i.cantidad)::integer as piezas from public.ticket_item i where i.ticket_id = t.id) it on true
   where p_todas or s1.zona_id = any (p_zonas) or p.zona_id = any (p_zonas);
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._ventas_base(p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public._ventas_base(p_todas boolean, p_zonas bigint[]) to service_role;


set check_function_bodies = false;

-- public._vis_fecha(t text)
CREATE OR REPLACE FUNCTION public._vis_fecha(t text)
 RETURNS date
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  if t is null or t !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return null; end if;
  return t::date;
exception when others then return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._vis_fecha(t text) from public, anon, authenticated, service_role;
grant execute on function public._vis_fecha(t text) to service_role;


set check_function_bodies = false;

-- public._vis_hora(t text)
CREATE OR REPLACE FUNCTION public._vis_hora(t text)
 RETURNS time without time zone
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
begin
  if t is null or t !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$' then return null; end if;
  return t::time;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._vis_hora(t text) from public, anon, authenticated, service_role;
grant execute on function public._vis_hora(t text) to service_role;


set check_function_bodies = false;

-- public.bitacora_accesos_inmutable()
CREATE OR REPLACE FUNCTION public.bitacora_accesos_inmutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'La bitácora de accesos no se puede modificar ni borrar';
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.bitacora_accesos_inmutable() from public, anon, authenticated, service_role;
grant execute on function public.bitacora_accesos_inmutable() to public;
grant execute on function public.bitacora_accesos_inmutable() to anon;
grant execute on function public.bitacora_accesos_inmutable() to authenticated;
grant execute on function public.bitacora_accesos_inmutable() to service_role;


set check_function_bodies = false;

-- public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer)
CREATE OR REPLACE FUNCTION public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  v_perm   text;
  v_lim    integer := least(greatest(coalesce(p_limite, 50), 1), 100);
  v_off    integer := greatest(coalesce(p_desplazamiento, 0), 0);
  -- el texto se busca tal cual: se escapan los comodines de LIKE
  v_q      text := case when nullif(btrim(coalesce(p_texto, '')), '') is null then null
                        else '%' || replace(replace(replace(lower(btrim(p_texto)), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;
  v_total  bigint;
  v_filas  jsonb;
begin
  v_perm := case p_tipo when 'accesos' then 'bitacora.accesos' when 'reclasificaciones' then 'bitacora.reclasificaciones' when 'metas' then 'bitacora.metas'
                  when 'exportaciones' then 'bitacora.exportaciones' when 'segmentos' then 'bitacora.segmentos' end;
  if v_perm is null then return jsonb_build_object('ok', false, 'error', 'tipo_invalido'); end if;

  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not (v_perm = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'requiere_todas_las_zonas'); end if;

  if p_tipo in ('accesos', 'exportaciones', 'segmentos') then
    select count(*) into v_total from public.bitacora_accesos b
     where (case p_tipo when 'exportaciones' then b.accion = 'clientes_exportados' when 'segmentos' then b.accion like 'segmento\_%'
                       else b.accion <> 'clientes_exportados' and b.accion not like 'segmento\_%' end)
       and (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', b.actor_nombre, b.actor_email, b.accion, b.objetivo_nombre, b.detalle::text)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.creado_el as fecha, b.actor_nombre as persona, b.actor_email as correo, b.accion, b.objetivo_tipo as "objetivoTipo", b.objetivo_nombre as "objetivoNombre", b.detalle
        from public.bitacora_accesos b
       where (case p_tipo when 'exportaciones' then b.accion = 'clientes_exportados' when 'segmentos' then b.accion like 'segmento\_%'
                       else b.accion <> 'clientes_exportados' and b.accion not like 'segmento\_%' end)
         and (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', b.actor_nombre, b.actor_email, b.accion, b.objetivo_nombre, b.detalle::text)) like v_q)
       order by b.creado_el desc, b.id desc limit v_lim offset v_off) r;

  elsif p_tipo = 'reclasificaciones' then
    select count(*) into v_total from public.ticket_item_bitacora b
     where (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', b.nombre_item, b.sku, b.ticket_id::text, b.tipo_cambio, b.usuario_nombre, b.usuario_email, b.usuario_rol)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.creado_el as fecha, b.ticket_id as "ticketId", b.ticket_item_id as "articuloId", b.nombre_item as articulo, b.sku, b.tipo_cambio as "tipoCambio",
             b.valor_anterior as anterior, b.valor_nuevo as nuevo, b.usuario_nombre as persona, b.usuario_email as correo, b.usuario_rol as rol
        from public.ticket_item_bitacora b
       where (p_desde is null or (b.creado_el at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.creado_el at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', b.nombre_item, b.sku, b.ticket_id::text, b.tipo_cambio, b.usuario_nombre, b.usuario_email, b.usuario_rol)) like v_q)
       order by b.creado_el desc, b.id desc limit v_lim offset v_off) r;

  else
    select count(*) into v_total from public.metas_bitacora b
      left join public.perfiles p on p.id = b.usuario_id left join public.promovendedoras pr on pr.id = b.promovendedora_id
     where (p_desde is null or (b.fecha_hora at time zone 'America/Mexico_City')::date >= p_desde)
       and (p_hasta is null or (b.fecha_hora at time zone 'America/Mexico_City')::date <= p_hasta)
       and (v_q is null or lower(concat_ws(' ', p.nombre, p.email, b.rol, b.accion, b.tipo_meta, pr.nombre, b.promovendedora_id, b.periodo, b.nivel, b.detalle, b.origen)) like v_q);
    select coalesce(jsonb_agg(to_jsonb(r) order by r.fecha desc, r.id desc), '[]'::jsonb) into v_filas from (
      select b.id, b.fecha_hora as fecha, coalesce(nullif(btrim(p.nombre), ''), p.email::text) as persona, p.email::text as correo, b.rol, b.accion, b.tipo_meta as "tipoMeta",
             pr.nombre as promovendedora, b.promovendedora_id as "promovendedoraId", b.periodo, b.nivel, b.clave, b.valor_anterior as anterior, b.valor_nuevo as nuevo, b.detalle, b.origen
        from public.metas_bitacora b
        left join public.perfiles p on p.id = b.usuario_id left join public.promovendedoras pr on pr.id = b.promovendedora_id
       where (p_desde is null or (b.fecha_hora at time zone 'America/Mexico_City')::date >= p_desde)
         and (p_hasta is null or (b.fecha_hora at time zone 'America/Mexico_City')::date <= p_hasta)
         and (v_q is null or lower(concat_ws(' ', p.nombre, p.email, b.rol, b.accion, b.tipo_meta, pr.nombre, b.promovendedora_id, b.periodo, b.nivel, b.detalle, b.origen)) like v_q)
       order by b.fecha_hora desc, b.id desc limit v_lim offset v_off) r;
  end if;

  return jsonb_build_object('ok', true, 'total', v_total, 'filas', v_filas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer) from public, anon, authenticated, service_role;
grant execute on function public.bitacora_listar(p_actor uuid, p_tipo text, p_desde date, p_hasta date, p_texto text, p_limite integer, p_desplazamiento integer) to service_role;


set check_function_bodies = false;

-- public.catalogos_listar(p_actor uuid)
CREATE OR REPLACE FUNCTION public.catalogos_listar(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a     record;
  v_z   jsonb;
  v_s   jsonb;
  v_sup jsonb;
  v_cad jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', z.id, 'nombre', z.nombre,
           'sucursales', (select count(*) from public.sucursales s where s.zona_id = z.id),
           'promovendedoras', (select count(*) from public.promovendedoras p where p.zona_id = z.id),
           'supervisoras', (select count(*) from public.supervisoras v where v.zona_id = z.id),
           'usuarios', (select count(*) from public.usuario_zonas u where u.zona_id = z.id)) order by z.nombre), '[]'::jsonb)
    into v_z
    from public.zonas z where a.todas or z.id = any (a.zonas);

  with tk as (
         select id, sum(n)::bigint as n
           from (select sucursal_id as id, count(*) as n from public.tickets where sucursal_id is not null group by 1
                 union all
                 select sucursal_secundaria_id, count(*) from public.tickets where sucursal_secundaria_id is not null group by 1) x
          group by id),
       asg as (select sucursal_id as id, count(*) as n from public.promovendedora_sucursal where estatus = 'activa' group by 1),
       so as (select distinct lower(btrim(tienda)) as t from public.sellout_liverpool)
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', s.id, 'nombre', s.nombre, 'cadena', s.cadena, 'zonaId', s.zona_id, 'zona', z.nombre,
           'supervisoraId', s.supervisora_id, 'supervisora', v.nombre, 'nombreSellout', s.nombre_sellout, 'codigoPostal', s.codigo_postal,
           'promovendedorasActivas', coalesce(asg.n, 0), 'tickets', coalesce(tk.n, 0),
           'sellout', (s.nombre_sellout is not null and exists (select 1 from so where so.t = lower(btrim(s.nombre_sellout))))) order by s.nombre), '[]'::jsonb)
    into v_s
    from public.sucursales s
    left join public.zonas z on z.id = s.zona_id
    left join public.supervisoras v on v.id = s.supervisora_id
    left join tk on tk.id = s.id
    left join asg on asg.id = s.id
   where a.todas or (s.zona_id is not null and s.zona_id = any (a.zonas));

  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'nombre', v.nombre, 'zonaId', v.zona_id, 'activa', v.estatus = 'activa') order by v.nombre), '[]'::jsonb) into v_sup from public.supervisoras v;
  select coalesce(jsonb_agg(distinct s.cadena order by s.cadena), '[]'::jsonb) into v_cad from public.sucursales s where s.cadena is not null and btrim(s.cadena) <> '';

  return jsonb_build_object('ok', true, 'zonas', v_z, 'sucursales', v_s, 'supervisoras', v_sup, 'cadenas', v_cad,
                            'puedeGestionar', 'catalogos.gestionar' = any (a.permisos),
                            'puedeGestionarZonas', ('catalogos.gestionar' = any (a.permisos)) and a.todas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.catalogos_listar(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.catalogos_listar(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
CREATE OR REPLACE FUNCTION public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
 RETURNS text
 LANGUAGE sql
AS $function$
  select d.marca
    from public.clasificar_marca_item_detalle(p_item_id, p_nombre, p_sku, p_origen, p_precio_unitario, p_precio_sin_descuento) d;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) from public, anon, authenticated, service_role;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to public;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to anon;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to authenticated;
grant execute on function public.clasificar_marca_item(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to service_role;


set check_function_bodies = false;

-- public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
CREATE OR REPLACE FUNCTION public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric)
 RETURNS TABLE(marca text, regla text)
 LANGUAGE plpgsql
AS $function$
declare
  c_sku_min constant integer := 6;  -- los SKU de menos caracteres no se buscan dentro del nombre
  v_manual  text;
begin
  -- ESCALÓN 0 (NUEVO · CORRECCIONES MANUALES MANDAN): mismo nombre y precio que un artículo corregido a mano.
  --   Si hay varias correcciones distintas, gana la más reciente. Solo cuentan los corregidos a mano, no los
  --   heredados, así que una corrección no se propaga en cadena.
  if p_precio_sin_descuento > 0 and btrim(coalesce(p_nombre, '')) <> '' then
    select ti.marca_tipo into v_manual
      from public.ticket_item ti
      left join lateral (
        select max(b.creado_el) as cuando from public.ticket_item_bitacora b where b.ticket_item_id = ti.id
      ) b on true
     where ti.clasificacion_manual = true
       and lower(btrim(coalesce(ti.marca_tipo, ''))) in ('seasons', 'externa')
       and ti.id <> coalesce(p_item_id, -1)
       and abs(ti.precio_sin_descuento - p_precio_sin_descuento) <= 1.00
       and public.nombres_equivalentes(ti.nombre, p_nombre)
     order by b.cuando desc nulls last, ti.id desc
     limit 1;

    if v_manual is not null then
      return query select case when lower(btrim(v_manual)) = 'seasons' then 'Seasons' else 'Externa' end, 'heredado_manual'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 1: los registros "Solo Texto" solo traen productos Seasons
  if p_origen = 'Solo Texto' then
    return query select 'Seasons'::text, 'texto'::text;
    return;
  end if;

  -- ESCALÓN 2: marcas externas conocidas
  if p_nombre ilike any (array['%ISDIN%', '%VICHY%', '%LA ROCHE%', '%CERAVE%', '%EUCERIN%', '%SKIN1004%', '%DR ALTHEA%', '%NIVEA%']) then
    return query select 'Externa'::text, 'marca_externa'::text;
    return;
  end if;

  -- ESCALÓN 3: el nombre dice SEASONS
  if p_nombre ilike '%SEASONS%' then
    return query select 'Seasons'::text, 'nombre_seasons'::text;
    return;
  end if;

  -- ESCALÓN 4: el SKU está en el catálogo maestro (un SKU vacío no cuenta)
  if p_sku is not null and btrim(p_sku) <> '' then
    if exists (select 1 from public.catalogo_maestro where sku = p_sku) then
      return query select 'Seasons'::text, 'sku_catalogo_maestro'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 5: el SKU está en el catálogo de Liverpool (un SKU vacío no cuenta)
  if p_sku is not null and btrim(p_sku) <> '' then
    if exists (select 1 from public.catalogo_liverpool where sku = p_sku) then
      return query select 'Seasons'::text, 'sku_catalogo_liverpool'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 5b: el nombre contiene el SKU de un producto del catálogo maestro (solo SKU de 6 o más caracteres;
  --   strpos en lugar de LIKE para que un % o _ dentro del SKU no funcione como comodín)
  if exists (select 1 from public.catalogo_maestro where length(btrim(sku)) >= c_sku_min and strpos(p_nombre, sku) > 0) then
    return query select 'Seasons'::text, 'nombre_contiene_sku_maestro'::text;
    return;
  end if;

  -- ESCALÓN 5c: lo mismo con el catálogo de Liverpool
  if exists (select 1 from public.catalogo_liverpool where length(btrim(sku)) >= c_sku_min and strpos(p_nombre, sku) > 0) then
    return query select 'Seasons'::text, 'nombre_contiene_sku_liverpool'::text;
    return;
  end if;

  -- ESCALÓN 6 (TOLERANCIA APLICADA): nombre parcial + precio original
  if p_nombre is not null and trim(p_nombre) <> '' and p_precio_sin_descuento > 0 then
    if exists (
      select 1 from public.catalogo_maestro
      where abs(precio_publico - p_precio_sin_descuento) <= 1.00
        and (nombre_producto ilike '%' || p_nombre || '%' or p_nombre ilike '%' || nombre_producto || '%')
    ) then
      return query select 'Seasons'::text, 'nombre_precio_catalogo'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 7 (TOLERANCIA APLICADA): abreviatura "S " + precio original
  if (p_nombre ilike 'S %' or p_nombre ilike '% S %') and p_precio_sin_descuento > 0 then
    if exists (select 1 from public.catalogo_maestro where abs(precio_publico - p_precio_sin_descuento) <= 1.00) then
      return query select 'Seasons'::text, 'abreviatura_s_precio'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 8 (TOLERANCIA APLICADA): contra el catálogo de sell-out
  if p_nombre is not null and trim(p_nombre) <> '' then
    if exists (
      select 1 from public.catalogo_sellout cs, unnest(cs.precios_historicos_con_iva) as p
      where (abs(p - p_precio_unitario) <= 1.00 or abs(p - p_precio_sin_descuento) <= 1.00)
        and (
          cs.producto ilike '%' || p_nombre || '%'
          or p_nombre ilike '%' || cs.producto || '%'
          or p_nombre ilike 'S %'
          or p_nombre ilike '% S %'
        )
    ) then
      return query select 'Seasons'::text, 'catalogo_sellout'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 9 (RESCATE): "raíz" (primeros 10 caracteres) + precio
  if p_nombre is not null and length(trim(p_nombre)) >= 8 and p_precio_sin_descuento > 0 then
    if exists (
      select 1 from public.catalogo_maestro
      where abs(precio_publico - p_precio_sin_descuento) <= 1.00
        and left(trim(p_nombre), 10) ilike left(nombre_producto, 10)
    ) then
      return query select 'Seasons'::text, 'raiz_precio_catalogo'::text;
      return;
    end if;

    if exists (
      select 1 from public.catalogo_sellout cs, unnest(cs.precios_historicos_con_iva) as p
      where (abs(p - p_precio_unitario) <= 1.00 or abs(p - p_precio_sin_descuento) <= 1.00)
        and left(trim(p_nombre), 10) ilike left(cs.producto, 10)
    ) then
      return query select 'Seasons'::text, 'raiz_precio_sellout'::text;
      return;
    end if;
  end if;

  -- ESCALÓN 10 (NUEVO · APRENDIDO): mismo nombre y precio que un artículo ya clasificado como Seasons
  --   (cualquiera: el clasificador, o corregido a mano). Precio: el original, con tolerancia de $1.00.
  if p_precio_sin_descuento > 0 and btrim(coalesce(p_nombre, '')) <> '' then
    if exists (
      select 1
        from public.ticket_item ti
       where ti.clasificado = true
         and lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons'
         and ti.id <> coalesce(p_item_id, -1)
         and abs(ti.precio_sin_descuento - p_precio_sin_descuento) <= 1.00
         and public.nombres_equivalentes(ti.nombre, p_nombre)
    ) then
      return query select 'Seasons'::text, 'aprendido'::text;
      return;
    end if;
  end if;

  return query select null::text, null::text;  -- ningún filtro coincidió
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) from public, anon, authenticated, service_role;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to public;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to anon;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to authenticated;
grant execute on function public.clasificar_marca_item_detalle(p_item_id bigint, p_nombre text, p_sku text, p_origen text, p_precio_unitario numeric, p_precio_sin_descuento numeric) to service_role;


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


set check_function_bodies = false;

-- public.cliente_compras(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.cliente_compras(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; c record; v_tz constant text := 'America/Mexico_City'; v_fotos boolean; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select cl.id, p.zona_id as promo_zona_id into c from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id where cl.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (c.promo_zona_id is null or not (c.promo_zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  v_fotos := 'clientes.fotos' = any (a.permisos);

  select jsonb_build_object(
           'ticketsTotal', (select count(*) from public.tickets t where t.cliente_id = p_id),
           'resumen', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(t.monto_total), 0)) from public.tickets t where t.cliente_id = p_id),
           'tickets', coalesce(jsonb_agg(jsonb_build_object(
               'id', x.id, 'fecha', (x.creado_el at time zone v_tz)::date, 'hora', to_char(x.creado_el at time zone v_tz, 'HH24:MI'), 'monto', x.monto_total,
               'sucursal', x.sucursal, 'zona', x.zona, 'vendedora', x.vendedora, 'plan', nullif(btrim(x.meses_sin_intereses), ''),
               'urlImagen', case when v_fotos then x.url_imagen end,
               'items', (select coalesce(jsonb_agg(jsonb_build_object(
                           'nombre', ti.nombre, 'sku', ti.sku, 'marca', coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar'), 'cantidad', ti.cantidad,
                           'precioUnitario', case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end,
                           'descuento', coalesce(ti.descuento_liverpool, 0), 'precioTotal', ti.precio_total) order by ti.nombre, ti.id), '[]'::jsonb)
                           from public.ticket_item ti where ti.ticket_id = x.id)
             ) order by x.creado_el desc), '[]'::jsonb))
    into v_res
    from (select t.id, t.creado_el, t.monto_total, t.meses_sin_intereses, t.url_imagen, s.nombre as sucursal, coalesce(zs.nombre, zv.nombre) as zona, pv.nombre as vendedora
            from public.tickets t
            left join public.sucursales s on s.id = t.sucursal_id left join public.zonas zs on zs.id = s.zona_id
            left join public.promovendedoras pv on pv.id = t.promovendedora_id left join public.zonas zv on zv.id = pv.zona_id
           where t.cliente_id = p_id order by t.creado_el desc limit 300) x;
  return jsonb_build_object('ok', true) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.cliente_compras(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.cliente_compras(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.cliente_perfil(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.cliente_perfil(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  c record;
  v_tz constant text := 'America/Mexico_City';
  v_ventas boolean;
  v_fotos boolean;
  v_prom boolean;
  v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select cl.id, cl.nombre, cl.telefono, cl.correo, cl.codigo_postal, cl.colonia, cl.nombre_ticket, cl.creado_el, cl.promovendedora_registro_id as pid,
         p.nombre as promo, p.zona_id as promo_zona_id, z.nombre as promo_zona
    into c
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
   where cl.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (c.promo_zona_id is null or not (c.promo_zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  v_ventas := 'ventas.ver' = any (a.permisos);
  v_fotos := 'clientes.fotos' = any (a.permisos);
  v_prom := 'promovendedoras.ver' = any (a.permisos);

  with tk as (
         select t.id, t.creado_el, (t.creado_el at time zone v_tz)::date as dia, (t.creado_el at time zone v_tz)::time as hora,
                t.monto_total, nullif(btrim(t.meses_sin_intereses), '') as msi, t.sucursal_id, t.promovendedora_id, t.url_imagen,
                s.nombre as sucursal, s.cadena,
                coalesce(s.zona_id, pv.zona_id) as zona_id, coalesce(zs.nombre, zv.nombre) as zona,
                pv.nombre as vendedora
           from public.tickets t
           left join public.sucursales s on s.id = t.sucursal_id
           left join public.zonas zs on zs.id = s.zona_id
           left join public.promovendedoras pv on pv.id = t.promovendedora_id
           left join public.zonas zv on zv.id = pv.zona_id
          where t.cliente_id = p_id),
       it0 as (
         select ti.ticket_id, ti.nombre, ti.sku, ti.cantidad, ti.precio_total, coalesce(ti.descuento_liverpool, 0) as descuento,
                coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar') as marca,
                lower(btrim(coalesce(ti.marca_tipo, ''))) = 'seasons' as es_seasons,
                public._clave_producto(ti.sku, ti.nombre) as clave,
                case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end as precio
           from public.ticket_item ti where ti.ticket_id in (select id from tk)),
       it as (select * from it0),
       pz as (select ticket_id, sum(cantidad) as piezas from it group by ticket_id),
       tp as (select k.*, coalesce(pz.piezas, 0) as piezas from tk k left join pz on pz.ticket_id = k.id)
  select jsonb_build_object(
    'resumen', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(monto_total), 0), 'piezas', coalesce(sum(piezas), 0),
                                          'primera', min(dia), 'ultima', max(dia), 'conMsi', count(*) filter (where msi ~ '[1-9]')) from tp),
    'zonas', (select coalesce(jsonb_agg(jsonb_build_object('zonaId', zid, 'zona', zn, 'tickets', n, 'monto', m) order by n desc, m desc, zn), '[]'::jsonb)
                from (select zona_id as zid, coalesce(zona, 'Sin zona') as zn, count(*) as n, sum(monto_total) as m from tp group by 1, 2) q),
    'sucursales', (select coalesce(jsonb_agg(jsonb_build_object('sucursalId', sid, 'sucursal', sn, 'cadena', cad, 'zona', zn, 'tickets', n, 'monto', m, 'ultima', u) order by n desc, m desc, u desc), '[]'::jsonb)
                     from (select sucursal_id as sid, coalesce(sucursal, 'Sin sucursal') as sn, max(cadena) as cad, max(zona) as zn, count(*) as n, sum(monto_total) as m, max(dia) as u from tp group by 1, 2) q),
    'vendedoras', (select coalesce(jsonb_agg(jsonb_build_object('id', case when v_prom then pid end, 'nombre', nm, 'zona', zn, 'tickets', n, 'monto', m, 'esRegistro', pid = c.pid) order by (pid = c.pid) desc, n desc, m desc, nm), '[]'::jsonb)
                     from (select tp.promovendedora_id as pid, coalesce(max(vendedora), 'Desconocida') as nm, max(zv.nombre) as zn, count(*) as n, sum(monto_total) as m
                             from tp left join public.promovendedoras pv2 on pv2.id = tp.promovendedora_id left join public.zonas zv on zv.id = pv2.zona_id group by tp.promovendedora_id) q),
    'productos', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'sku', sku, 'marca', marca, 'piezas', z, 'monto', m, 'compras', n, 'ultima', u) order by m desc, z desc, nombre), '[]'::jsonb)
                    from (select min(i.nombre) as nombre, max(i.sku) as sku, min(i.marca) as marca, sum(i.cantidad) as z, sum(i.precio_total) as m, count(distinct i.ticket_id) as n, max(k.dia) as u
                            from it i join tk k on k.id = i.ticket_id group by i.clave order by sum(i.precio_total) desc, sum(i.cantidad) desc, min(i.nombre) limit 100) q),
    'marcas', (select coalesce(jsonb_agg(jsonb_build_object('marca', marca, 'piezas', z, 'monto', m) order by m desc), '[]'::jsonb)
                 from (select marca, sum(cantidad) as z, sum(precio_total) as m from it group by 1) q),
    'descuentos', (select jsonb_build_object('conDescuento', count(*) filter (where descuento > 0), 'articulos', count(*)) from it),
    'planes', (select coalesce(jsonb_agg(jsonb_build_object('valor', msi, 'tickets', n) order by n desc, msi), '[]'::jsonb)
                 from (select msi, count(*) as n from tp where msi is not null group by 1) q),
    'meses', (select coalesce(jsonb_agg(jsonb_build_object('mes', mes, 'tickets', n, 'monto', m) order by mes), '[]'::jsonb)
                from (select to_char(dia, 'YYYY-MM') as mes, count(*) as n, sum(monto_total) as m from tp group by 1) q),
    'ticketsTotal', (select count(*) from tp),
    'tickets', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', x.id, 'fecha', x.dia, 'hora', left(x.hora::text, 5), 'monto', x.monto_total, 'piezas', x.piezas, 'sucursal', x.sucursal, 'zona', x.zona,
                  'vendedora', x.vendedora, 'plan', x.msi, 'urlImagen', case when v_fotos then x.url_imagen end,
                  'items', (select coalesce(jsonb_agg(jsonb_build_object('nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precioTotal', i.precio_total, 'marca', i.marca,
                                                                           'esSeasons', i.es_seasons)
                                                  order by i.nombre), '[]'::jsonb) from it i where i.ticket_id = x.id)
                ) order by x.creado_el desc), '[]'::jsonb) from (select * from tp order by creado_el desc limit 100) x)
  ) into v_res;

  return jsonb_build_object('ok', true,
    'cliente', jsonb_build_object('id', c.id, 'nombre', c.nombre, 'telefono', c.telefono, 'correo', c.correo, 'codigoPostal', c.codigo_postal, 'colonia', c.colonia,
                                  'nombreTicket', c.nombre_ticket, 'registro', (c.creado_el at time zone v_tz)::date,
                                  'registradaPor', jsonb_build_object('id', case when v_prom then c.pid end, 'nombre', c.promo, 'zonaId', c.promo_zona_id, 'zona', c.promo_zona)),
    'permisos', jsonb_build_object('ventas', v_ventas, 'promovendedoras', v_prom, 'fotos', v_fotos)) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.cliente_perfil(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.cliente_perfil(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb)
CREATE OR REPLACE FUNCTION public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_visibles bigint;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) or not ('clientes.exportar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if p_filtros is not null and (jsonb_typeof(p_filtros) <> 'object' or length(p_filtros::text) > 2000) then return jsonb_build_object('ok', false, 'error', 'filtros_invalidos'); end if;
  select count(*) into v_visibles from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id where a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas));
  if p_filas is null or p_con_correo is null or p_filas < 1 or p_con_correo < 0 or p_con_correo > p_filas or p_filas > v_visibles then return jsonb_build_object('ok', false, 'error', 'filas_invalidas'); end if;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'clientes_exportados', 'cliente', null, case when p_filtros ->> 'destino' = 'Excel' then 'Excel' else 'HubSpot' end,
          jsonb_build_object('filas', p_filas, 'conCorreo', p_con_correo, 'filtros', coalesce(p_filtros, '{}'::jsonb) - 'destino' - 'lineas', 'lineas', p_filtros -> 'lineas'));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb) from public, anon, authenticated, service_role;
grant execute on function public.clientes_exportacion_registrar(p_actor uuid, p_filas integer, p_con_correo integer, p_filtros jsonb) to service_role;


set check_function_bodies = false;

-- public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[])
CREATE OR REPLACE FUNCTION public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; v_tz constant text := 'America/Mexico_City'; v_ids bigint[]; v_vistos bigint; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) or not ('clientes.exportar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_ids := coalesce(array(select distinct x from unnest(coalesce(p_ids, '{}'::bigint[])) x where x is not null), '{}'::bigint[]);
  if cardinality(v_ids) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_clientes'); end if;
  if cardinality(v_ids) > 1000 then return jsonb_build_object('ok', false, 'error', 'demasiados_ids'); end if;

  select count(*) into v_vistos from public.clientes cl join public.promovendedoras p on p.id = cl.promovendedora_registro_id
   where cl.id = any (v_ids) and (a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas)));

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', cl.id, 'nombre', cl.nombre, 'telefono', cl.telefono, 'correo', cl.correo, 'codigoPostal', cl.codigo_postal, 'colonia', cl.colonia, 'zona', z.nombre, 'promovendedora', p.nombre,
           'compras', coalesce(m.compras, 0), 'totalGastado', coalesce(m.monto, 0), 'primeraCompra', m.primera, 'ultimaCompra', m.ultima,
           'lineas', coalesce(l.lineas, '[]'::jsonb)) order by cl.creado_el desc, cl.id desc), '[]'::jsonb)
    into v_res
    from public.clientes cl
    join public.promovendedoras p on p.id = cl.promovendedora_registro_id
    left join public.zonas z on z.id = p.zona_id
    left join (select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto, min((t.creado_el at time zone v_tz)::date) as primera, max((t.creado_el at time zone v_tz)::date) as ultima
                 from public.tickets t where t.cliente_id = any (v_ids) group by t.cliente_id) m on m.cliente_id = cl.id
    left join (select t.cliente_id, jsonb_agg(jsonb_build_object(
                       'ticket', t.id, 'fecha', (t.creado_el at time zone v_tz)::date, 'hora', to_char(t.creado_el at time zone v_tz, 'HH24:MI'), 'sucursal', s.nombre, 'vendedora', pv.nombre,
                       'plan', nullif(btrim(t.meses_sin_intereses), ''), 'totalTicket', t.monto_total,
                       'producto', ti.nombre, 'sku', ti.sku, 'marca', coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar'), 'cantidad', ti.cantidad,
                       'precioUnitario', case when ti.precio_unitario > 0 then ti.precio_unitario else round(ti.precio_total / nullif(ti.cantidad, 0), 2) end,
                       'descuento', coalesce(ti.descuento_liverpool, 0), 'totalLinea', ti.precio_total) order by t.creado_el desc, t.id desc, ti.nombre, ti.id) as lineas
                 from public.tickets t
                 join public.ticket_item ti on ti.ticket_id = t.id
                 left join public.sucursales s on s.id = t.sucursal_id left join public.promovendedoras pv on pv.id = t.promovendedora_id
                where t.cliente_id = any (v_ids) group by t.cliente_id) l on l.cliente_id = cl.id
   where cl.id = any (v_ids) and (a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas)));

  return jsonb_build_object('ok', true, 'omitidos', cardinality(v_ids) - v_vistos, 'clientes', v_res);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.clientes_exportar_detalle(p_actor uuid, p_ids bigint[]) to service_role;


set check_function_bodies = false;

-- public.clientes_listar(p_actor uuid)
CREATE OR REPLACE FUNCTION public.clientes_listar(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
  v_tz constant text := 'America/Mexico_City';
  v_prom boolean;
  v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_prom := 'promovendedoras.ver' = any (a.permisos);

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'nombre', x.nombre, 'telefono', x.telefono, 'correo', x.correo, 'codigoPostal', x.codigo_postal, 'colonia', x.colonia,
           'nombreTicket', x.nombre_ticket, 'creadoEl', x.creado_el, 'promovendedoraId', case when v_prom then x.pid end, 'promovendedora', x.promo,
           'zonaId', x.zid, 'zona', x.zona, 'compras', x.compras, 'totalGastado', x.monto, 'ultimaCompra', x.ultima, 'primeraCompra', x.primera,
           'sucursalFavorita', x.fav,
           'productos', coalesce(x.productos, '[]'::jsonb), 'productosTotal', coalesce(x.productos_total, 0))
         order by x.creado_el desc, x.id desc), '[]'::jsonb)
    into v_res
    from (
      select cl.id, cl.nombre, cl.telefono, cl.correo, cl.codigo_postal, cl.colonia, cl.nombre_ticket, cl.creado_el,
             p.id as pid, p.nombre as promo, z.id as zid, z.nombre as zona,
             coalesce(m.compras, 0) as compras, coalesce(m.monto, 0) as monto, m.ultima, m.primera, f.nombre as fav, pd.productos, pd.total as productos_total
        from public.clientes cl
        join public.promovendedoras p on p.id = cl.promovendedora_registro_id
        left join public.zonas z on z.id = p.zona_id
        left join (
          select t.cliente_id, count(*) as compras, sum(t.monto_total) as monto,
                 max((t.creado_el at time zone v_tz)::date) as ultima, min((t.creado_el at time zone v_tz)::date) as primera
            from public.tickets t where t.cliente_id is not null group by t.cliente_id
        ) m on m.cliente_id = cl.id
        left join (
          select distinct on (q.cliente_id) q.cliente_id, q.nombre
            from (select t.cliente_id, s.nombre, count(*) as n, sum(t.monto_total) as mt
                    from public.tickets t join public.sucursales s on s.id = t.sucursal_id
                   where t.cliente_id is not null group by t.cliente_id, s.id, s.nombre) q
           order by q.cliente_id, q.n desc, q.mt desc, q.nombre
        ) f on f.cliente_id = cl.id
        left join (
          -- los 3 productos que compró más recientemente (con cuántas piezas en total) y cuántos productos distintos ha comprado
          select q.cliente_id, jsonb_agg(jsonb_build_object('nombre', q.nombre, 'piezas', q.piezas) order by q.rn) filter (where q.rn <= 3) as productos, max(q.rn) as total
            from (select a2.cliente_id, a2.nombre, a2.piezas, row_number() over (partition by a2.cliente_id order by a2.ultima desc, a2.nombre) as rn
                    from (select t.cliente_id, (array_agg(ti.nombre order by t.creado_el desc))[1] as nombre, sum(ti.cantidad) as piezas, max(t.creado_el) as ultima
                            from public.ticket_item ti join public.tickets t on t.id = ti.ticket_id
                           where t.cliente_id is not null group by t.cliente_id, lower(regexp_replace(btrim(ti.nombre), '\s+', ' ', 'g'))) a2) q
           group by q.cliente_id
        ) pd on pd.cliente_id = cl.id
       where a.todas or (p.zona_id is not null and p.zona_id = any (a.zonas))
    ) x;

  return jsonb_build_object('ok', true, 'clientes', v_res);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.clientes_listar(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.clientes_listar(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public.crear_perfil_sin_acceso()
CREATE OR REPLACE FUNCTION public.crear_perfil_sin_acceso()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rol uuid;
begin
  select id into v_rol from public.roles where es_sistema and nombre = 'Sin acceso';
  if v_rol is null then
    return new;  -- no debería pasar; no se bloquea el alta
  end if;
  insert into public.perfiles (id, email, nombre, rol_id, origen)
  values (
    new.id,
    coalesce(new.email, 'sin-correo-' || new.id),
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'nombre'), ''), new.email),
    v_rol,
    'automatico'
  )
  on conflict (id) do nothing;
  return new;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.crear_perfil_sin_acceso() from public, anon, authenticated, service_role;
grant execute on function public.crear_perfil_sin_acceso() to public;
grant execute on function public.crear_perfil_sin_acceso() to anon;
grant execute on function public.crear_perfil_sin_acceso() to authenticated;
grant execute on function public.crear_perfil_sin_acceso() to service_role;


set check_function_bodies = false;

-- public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone)
CREATE OR REPLACE FUNCTION public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d jsonb; w jsonb; x jsonb;
  v_mes_id bigint;
begin
  for d in select value from jsonb_array_elements(coalesce(p_docs, '[]'::jsonb)) loop
    delete from metas_dia
     where promovendedora_id = d->>'p' and tipo = d->>'tipo'
       and fecha between (d->>'fecha_inicio')::date and (d->>'fecha_fin')::date;
    select id into v_mes_id from metas_mes
     where promovendedora_id = d->>'p' and tipo = d->>'tipo'
       and anio = (d->>'anio')::int and mes = (d->>'mes')::int;
    if v_mes_id is not null then
      delete from metas_semana where meta_mes_id = v_mes_id;
    end if;

    if coalesce((d->>'borrar')::boolean, false) then      -- el mes queda sin meta de este tipo
      if v_mes_id is not null then delete from metas_mes where id = v_mes_id; end if;
      continue;
    end if;

    if v_mes_id is null then
      insert into metas_mes (tipo, promovendedora_id, supervisora_id, anio, mes, semana_iso_inicio, semana_iso_fin,
                             fecha_inicio, fecha_fin, monto, actualizado_el, actualizado_por)
      values (d->>'tipo', d->>'p', nullif(d->>'supervisora_id', '')::bigint, (d->>'anio')::int, (d->>'mes')::int,
              (d->>'semana_iso_inicio')::int, (d->>'semana_iso_fin')::int,
              (d->>'fecha_inicio')::date, (d->>'fecha_fin')::date, (d->>'monto')::numeric, p_ahora, p_usuario)
      returning id into v_mes_id;
    else
      update metas_mes
         set supervisora_id = nullif(d->>'supervisora_id', '')::bigint,
             semana_iso_inicio = (d->>'semana_iso_inicio')::int, semana_iso_fin = (d->>'semana_iso_fin')::int,
             fecha_inicio = (d->>'fecha_inicio')::date, fecha_fin = (d->>'fecha_fin')::date,
             monto = (d->>'monto')::numeric, actualizado_el = p_ahora, actualizado_por = p_usuario
       where id = v_mes_id;
    end if;

    for w in select value from jsonb_array_elements(coalesce(d->'w', '[]'::jsonb)) loop
      insert into metas_semana (meta_mes_id, tipo, promovendedora_id, anio_iso, semana_iso, semana_inicio, semana_fin, monto, actualizado_el)
      values (v_mes_id, d->>'tipo', d->>'p', (w->>'anio_iso')::int, (w->>'semana_iso')::int,
              (w->>'inicio')::date, (w->>'fin')::date, (w->>'monto')::numeric, p_ahora);
    end loop;

    for x in select value from jsonb_array_elements(coalesce(d->'d', '[]'::jsonb)) loop
      insert into metas_dia (meta_semana_id, tipo, promovendedora_id, fecha, monto, actualizado_el)
      values ((select id from metas_semana where meta_mes_id = v_mes_id and semana_inicio = (x->>'semana_inicio')::date),
              d->>'tipo', d->>'p', (x->>'fecha')::date, (x->>'monto')::numeric, p_ahora);
    end loop;
  end loop;

  insert into metas_bitacora (fecha_hora, usuario_id, rol, accion, tipo_meta, promovendedora_id, periodo, nivel, clave,
                              valor_anterior, valor_nuevo, detalle, origen)
  select p_ahora, p_usuario, b.rol, b.accion, b.tipo_meta, b.promovendedora_id, b.periodo, b.nivel, b.clave::date,
         b.valor_anterior, b.valor_nuevo, b.detalle, coalesce(b.origen, 'dashboard')
    from jsonb_to_recordset(coalesce(p_bitacora, '[]'::jsonb))
         as b(rol text, accion text, tipo_meta text, promovendedora_id text, periodo text, nivel text, clave text,
              valor_anterior numeric, valor_nuevo numeric, detalle text, origen text);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.dashboard_pdv_guardar_metas(p_docs jsonb, p_bitacora jsonb, p_usuario uuid, p_ahora timestamp with time zone) to service_role;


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


set check_function_bodies = false;

-- public.liberar_mensajes_atorados(p_minutos integer)
CREATE OR REPLACE FUNCTION public.liberar_mensajes_atorados(p_minutos integer DEFAULT 15)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  n integer;
begin
  if p_minutos is null or p_minutos < 1 then raise exception 'p_minutos debe ser al menos 1'; end if;
  update public.mensajes_crudos
     set status = case when coalesce(intentos_fallidos, 0) + 1 >= 3 then 'dlq' else 'pendiente' end,
         intentos_fallidos = coalesce(intentos_fallidos, 0) + 1,
         ultimo_error = 'atorado_en_proceso',
         en_proceso_desde = null
   where status = 'en_proceso'
     and en_proceso_desde is not null
     and en_proceso_desde < now() - make_interval(mins => p_minutos);
  get diagnostics n = row_count;
  return n;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.liberar_mensajes_atorados(p_minutos integer) from public, anon, authenticated, service_role;
grant execute on function public.liberar_mensajes_atorados(p_minutos integer) to service_role;


set check_function_bodies = false;

-- public.mensajes_reintentar(p_actor uuid, p_ids bigint[])
CREATE OR REPLACE FUNCTION public.mensajes_reintentar(p_actor uuid, p_ids bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a          record;
  r          record;
  v_ids      bigint[];
  v_ok       bigint[] := '{}';
  v_omitidos jsonb := '[]'::jsonb;
  v_log      jsonb := '[]'::jsonb;
  v_vistos   bigint[] := '{}';
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('mensajes.reintentar' = any (a.permisos)) or not ('mensajes.ver' = any (a.permisos))
     or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  v_ids := array(select distinct x from unnest(coalesce(p_ids, '{}'::bigint[])) x where x is not null and x > 0 order by x);
  if coalesce(array_length(v_ids, 1), 0) < 1 or array_length(v_ids, 1) > 200 then
    return jsonb_build_object('ok', false, 'error', 'ids_invalidos');
  end if;

  -- se bloquean las filas para que el procesador no las toque a la vez
  for r in
    select m.id, m.telefono_promovendedora as tel, m.status, m.ultimo_error, p.id as prom_id, p.nombre as prom_nombre, p.zona_id
      from public.mensajes_crudos m
      left join public.promovendedoras p on p.telefono = m.telefono_promovendedora
     where m.id = any (v_ids)
     order by m.id
       for update of m
  loop
    v_vistos := v_vistos || r.id;
    if r.status is distinct from 'dlq' then
      v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'no_esta_en_error');
    elsif not a.todas and (r.zona_id is null or not (r.zona_id = any (a.zonas))) then
      v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'fuera_de_alcance');
    else
      update public.mensajes_crudos set status = 'pendiente', intentos_fallidos = 0, ultimo_error = null, en_proceso_desde = null where id = r.id;
      v_ok := v_ok || r.id;
      v_log := v_log || jsonb_build_object('id', r.id, 'tel', r.tel, 'prom_id', r.prom_id, 'prom_nombre', r.prom_nombre, 'error', left(coalesce(r.ultimo_error, ''), 300));
    end if;
  end loop;

  -- los que no existen
  for r in select x as id from unnest(v_ids) x where not (x = any (v_vistos)) loop
    v_omitidos := v_omitidos || jsonb_build_object('id', r.id, 'motivo', 'no_encontrado');
  end loop;

  -- bitácora: una fila por promovendedora (o por teléfono, si no está registrado)
  if jsonb_array_length(v_log) > 0 then
    insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
    select p_actor, a.nombre, a.email, 'mensaje_reintentado', 'promovendedora', g.prom_id, coalesce(g.prom_nombre, g.tel),
           jsonb_build_object('telefono', g.tel, 'mensajes', g.mensajes)
      from (select x.tel, x.prom_id, x.prom_nombre,
                   jsonb_agg(jsonb_build_object('id', x.id, 'error', x.error) order by x.id) as mensajes
              from jsonb_to_recordset(v_log) as x(id bigint, tel text, prom_id text, prom_nombre text, error text)
             group by x.tel, x.prom_id, x.prom_nombre) g;
  end if;

  return jsonb_build_object('ok', true, 'reiniciados', coalesce(array_length(v_ok, 1), 0), 'ids', to_jsonb(v_ok), 'omitidos', v_omitidos);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.mensajes_reintentar(p_actor uuid, p_ids bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.mensajes_reintentar(p_actor uuid, p_ids bigint[]) to service_role;


set check_function_bodies = false;

-- public.nombres_equivalentes(a text, b text)
CREATE OR REPLACE FUNCTION public.nombres_equivalentes(a text, b text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when btrim(coalesce(a, '')) = '' or btrim(coalesce(b, '')) = '' then false
    else lower(btrim(a)) = lower(btrim(b))
      or (
        length(btrim(a)) >= 8 and length(btrim(b)) >= 8
        and (
          left(lower(btrim(a)), length(btrim(b))) = lower(btrim(b))
          or left(lower(btrim(b)), length(btrim(a))) = lower(btrim(a))
        )
      )
  end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.nombres_equivalentes(a text, b text) from public, anon, authenticated, service_role;
grant execute on function public.nombres_equivalentes(a text, b text) to public;
grant execute on function public.nombres_equivalentes(a text, b text) to anon;
grant execute on function public.nombres_equivalentes(a text, b text) to authenticated;
grant execute on function public.nombres_equivalentes(a text, b text) to service_role;


set check_function_bodies = false;

-- public.obtener_acceso(p_usuario uuid)
CREATE OR REPLACE FUNCTION public.obtener_acceso(p_usuario uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'id',              p.id,
           'email',           p.email,
           'nombre',          p.nombre,
           'activo',          p.activo,
           'rolId',           r.id,
           'rol',             r.nombre,
           'todasLasZonas',   p.todas_las_zonas,
           'cambiarPassword', p.cambiar_password,
           'zonas',    coalesce((select jsonb_agg(uz.zona_id order by uz.zona_id) from public.usuario_zonas uz where uz.usuario_id = p.id), '[]'::jsonb),
           'permisos', coalesce((select jsonb_agg(rp.permiso_clave order by rp.permiso_clave) from public.rol_permisos rp where rp.rol_id = p.rol_id), '[]'::jsonb)
         )
    from public.perfiles p
    join public.roles r on r.id = p.rol_id
   where p.id = p_usuario;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.obtener_acceso(p_usuario uuid) from public, anon, authenticated, service_role;
grant execute on function public.obtener_acceso(p_usuario uuid) to service_role;


set check_function_bodies = false;

-- public.obtener_telefonos_listos()
CREATE OR REPLACE FUNCTION public.obtener_telefonos_listos()
 RETURNS TABLE(telefono_promovendedora character varying)
 LANGUAGE sql
AS $function$
  SELECT DISTINCT m.telefono_promovendedora
  FROM public.mensajes_crudos m
  WHERE m.status = 'pendiente'
    AND m.intentos_fallidos < 3
    AND NOT EXISTS (
      SELECT 1 
      FROM public.mensajes_crudos sub
      WHERE sub.telefono_promovendedora = m.telefono_promovendedora
        AND sub.status = 'pendiente'
        AND sub.created_at > (NOW() - INTERVAL '3 minutes')
    )
  LIMIT 5;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.obtener_telefonos_listos() from public, anon, authenticated, service_role;
grant execute on function public.obtener_telefonos_listos() to public;
grant execute on function public.obtener_telefonos_listos() to anon;
grant execute on function public.obtener_telefonos_listos() to authenticated;
grant execute on function public.obtener_telefonos_listos() to service_role;


set check_function_bodies = false;

-- public.password_cambiada(p_usuario uuid)
CREATE OR REPLACE FUNCTION public.password_cambiada(p_usuario uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t record;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into t from public._perfil_alcance(p_usuario);
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  update public.perfiles set cambiar_password = false, actualizado_el = now() where id = p_usuario and cambiar_password;
  if found then
    insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
    values (p_usuario, t.nombre, t.email, 'password_cambiada', 'usuario', p_usuario::text, t.nombre, jsonb_build_object('email', t.email));
  end if;
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.password_cambiada(p_usuario uuid) from public, anon, authenticated, service_role;
grant execute on function public.password_cambiada(p_usuario uuid) to service_role;


set check_function_bodies = false;

-- public.promovendedora_crear(p_actor uuid, p_nombre text, p_telefono text, p_zona_id bigint, p_supervisora_id bigint, p_sucursales bigint[])
CREATE OR REPLACE FUNCTION public.promovendedora_crear(p_actor uuid, p_nombre text, p_telefono text, p_zona_id bigint, p_supervisora_id bigint, p_sucursales bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_tel    text := regexp_replace(coalesce(p_telefono, ''), '\D', '', 'g');
  v_zona   text;
  v_sup    text;
  v_prev   record;
  v_suc    bigint[];
  v_snom   text[];
begin
  perform pg_advisory_xact_lock(hashtext('promovendedoras'));

  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if char_length(v_tel) <> 10 then return jsonb_build_object('ok', false, 'error', 'telefono_invalido'); end if;

  select nombre into v_zona from public.zonas where id = p_zona_id;
  if p_zona_id is null or v_zona is null then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
  if not a.todas and not (p_zona_id = any (a.zonas)) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  select nombre into v_sup from public.supervisoras where id = p_supervisora_id and estatus = 'activa';
  if p_supervisora_id is null or v_sup is null then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;

  select coalesce(array_agg(distinct x order by x), '{}') into v_suc from unnest(coalesce(p_sucursales, '{}')) x where x is not null;
  if cardinality(v_suc) < 1 or cardinality(v_suc) > 50 then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
  if (select count(*) from public.sucursales where id = any (v_suc)) <> cardinality(v_suc) then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
  if not a.todas and exists (select 1 from public.sucursales s where s.id = any (v_suc) and (s.zona_id is null or not (s.zona_id = any (a.zonas)))) then
    return jsonb_build_object('ok', false, 'error', 'sin_poder_sucursal');
  end if;
  if exists (select 1 from public.sucursales s where s.id = any (v_suc) and s.zona_id is distinct from p_zona_id) then
    return jsonb_build_object('ok', false, 'error', 'sucursal_fuera_de_zona');
  end if;

  select id, nombre, estatus into v_prev from public.promovendedoras where telefono = v_tel or id = v_tel limit 1;
  if found then return jsonb_build_object('ok', false, 'error', 'telefono_repetido', 'detalle', jsonb_build_object('nombre', v_prev.nombre, 'estatus', v_prev.estatus, 'id', v_prev.id)); end if;

  insert into public.promovendedoras (id, nombre, telefono, estatus, supervisora_id, zona_id) values (v_tel, v_nombre, v_tel, 'activa', p_supervisora_id, p_zona_id);
  insert into public.promovendedora_sucursal (promovendedora_id, sucursal_id, estatus) select v_tel, x, 'activa' from unnest(v_suc) x;
  select coalesce(array_agg(nombre order by nombre), '{}') into v_snom from public.sucursales where id = any (v_suc);

  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'promovendedora_creada', 'promovendedora', v_tel, v_nombre,
          jsonb_build_object('telefono', v_tel, 'zona', v_zona, 'supervisora', v_sup, 'sucursales', to_jsonb(v_snom)));
  return jsonb_build_object('ok', true, 'id', v_tel);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'telefono_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_crear(p_actor uuid, p_nombre text, p_telefono text, p_zona_id bigint, p_supervisora_id bigint, p_sucursales bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_crear(p_actor uuid, p_nombre text, p_telefono text, p_zona_id bigint, p_supervisora_id bigint, p_sucursales bigint[]) to service_role;


set check_function_bodies = false;

-- public.promovendedora_editar(p_actor uuid, p_id text, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.promovendedora_editar(p_actor uuid, p_id text, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a         record;
  t         record;
  c         jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_nombre  text;
  v_zona    bigint;
  v_sup     bigint;
  v_estatus text;
  v_zn_ant  text; v_zn_nue text; v_sp_ant text; v_sp_nue text;
  v_accion  text;
  v_actuales bigint[]; v_objetivo bigint[]; v_alta bigint[]; v_baja bigint[];
  v_cambia_suc boolean := false;
  v_sn_ant  text[]; v_sn_nue text[];
begin
  perform pg_advisory_xact_lock(hashtext('promovendedoras'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;

  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select * into t from public.promovendedoras where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (t.zona_id is null or not (t.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  v_nombre := t.nombre; v_zona := t.zona_id; v_sup := t.supervisora_id; v_estatus := t.estatus;
  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') <> 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_nombre := btrim(c ->> 'nombre');
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  end if;
  if c ? 'zona_id' then
    if jsonb_typeof(c -> 'zona_id') <> 'number' or (c ->> 'zona_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
    v_zona := (c ->> 'zona_id')::bigint;
    if v_zona is distinct from t.zona_id then
      if not exists (select 1 from public.zonas where id = v_zona) then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
      if not a.todas and not (v_zona = any (a.zonas)) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
    end if;
  end if;
  if c ? 'supervisora_id' then
    if jsonb_typeof(c -> 'supervisora_id') <> 'number' or (c ->> 'supervisora_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;
    v_sup := (c ->> 'supervisora_id')::bigint;
    if v_sup is distinct from t.supervisora_id and not exists (select 1 from public.supervisoras where id = v_sup and estatus = 'activa') then
      return jsonb_build_object('ok', false, 'error', 'supervisora_invalida');
    end if;
  end if;
  if c ? 'estatus' then
    if jsonb_typeof(c -> 'estatus') <> 'string' or (c ->> 'estatus') not in ('activa', 'inactiva') then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
    v_estatus := c ->> 'estatus';
  end if;

  select coalesce(array_agg(distinct sucursal_id order by sucursal_id), '{}') into v_actuales from public.promovendedora_sucursal where promovendedora_id = p_id and estatus = 'activa';
  v_objetivo := v_actuales;
  if c ? 'sucursal_ids' then
    if jsonb_typeof(c -> 'sucursal_ids') <> 'array' then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
    if exists (select 1 from jsonb_array_elements(c -> 'sucursal_ids') e where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]+$') then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
    select coalesce(array_agg(distinct (e #>> '{}')::bigint order by (e #>> '{}')::bigint), '{}') into v_objetivo from jsonb_array_elements(c -> 'sucursal_ids') e;
    if cardinality(v_objetivo) < 1 or cardinality(v_objetivo) > 50 then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
    if (select count(*) from public.sucursales where id = any (v_objetivo)) <> cardinality(v_objetivo) then return jsonb_build_object('ok', false, 'error', 'sucursales_invalidas'); end if;
    v_alta := array(select unnest(v_objetivo) except select unnest(v_actuales));
    v_baja := array(select unnest(v_actuales) except select unnest(v_objetivo));
    if cardinality(v_alta) > 0 and exists (select 1 from public.sucursales s where s.id = any (v_alta) and s.zona_id is distinct from v_zona) then
      return jsonb_build_object('ok', false, 'error', 'sucursal_fuera_de_zona');
    end if;
    if not a.todas and exists (select 1 from public.sucursales s where s.id = any (v_alta || v_baja) and (s.zona_id is null or not (s.zona_id = any (a.zonas)))) then
      return jsonb_build_object('ok', false, 'error', 'sin_poder_sucursal');
    end if;
    v_cambia_suc := cardinality(v_alta) + cardinality(v_baja) > 0;
  end if;

  if v_nombre = t.nombre and v_zona is not distinct from t.zona_id and v_sup is not distinct from t.supervisora_id and v_estatus is not distinct from t.estatus and not v_cambia_suc then
    return jsonb_build_object('ok', true, 'sinCambios', true);
  end if;

  update public.promovendedoras set nombre = v_nombre, zona_id = v_zona, supervisora_id = v_sup, estatus = v_estatus, actualizado_el = now() where id = p_id;
  if v_cambia_suc then
    update public.promovendedora_sucursal set estatus = 'activa', actualizado_el = now() where promovendedora_id = p_id and sucursal_id = any (v_alta);
    insert into public.promovendedora_sucursal (promovendedora_id, sucursal_id, estatus)
    select p_id, x, 'activa' from unnest(v_alta) x where not exists (select 1 from public.promovendedora_sucursal ps where ps.promovendedora_id = p_id and ps.sucursal_id = x);
    update public.promovendedora_sucursal set estatus = 'inactiva', actualizado_el = now() where promovendedora_id = p_id and sucursal_id = any (v_baja) and estatus = 'activa';
  end if;

  select nombre into v_zn_ant from public.zonas where id = t.zona_id;               select nombre into v_zn_nue from public.zonas where id = v_zona;
  select nombre into v_sp_ant from public.supervisoras where id = t.supervisora_id; select nombre into v_sp_nue from public.supervisoras where id = v_sup;
  select coalesce(array_agg(nombre order by nombre), '{}') into v_sn_ant from public.sucursales where id = any (v_actuales);
  select coalesce(array_agg(nombre order by nombre), '{}') into v_sn_nue from public.sucursales where id = any (v_objetivo);
  v_accion := case when v_estatus is distinct from t.estatus and v_estatus = 'inactiva' then 'promovendedora_desactivada'
                   when v_estatus is distinct from t.estatus and v_estatus = 'activa' then 'promovendedora_reactivada'
                   else 'promovendedora_editada' end;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, v_accion, 'promovendedora', p_id, v_nombre,
          jsonb_build_object('telefono', t.telefono,
                             'antes',   jsonb_build_object('nombre', t.nombre, 'zona', v_zn_ant, 'supervisora', v_sp_ant, 'estatus', t.estatus, 'sucursales', to_jsonb(v_sn_ant)),
                             'despues', jsonb_build_object('nombre', v_nombre, 'zona', v_zn_nue, 'supervisora', v_sp_nue, 'estatus', v_estatus, 'sucursales', to_jsonb(v_sn_nue))));
  return jsonb_build_object('ok', true, 'sinCambios', false, 'accion', v_accion);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_editar(p_actor uuid, p_id text, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_editar(p_actor uuid, p_id text, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.promovendedora_perfil(p_actor uuid, p_id text)
CREATE OR REPLACE FUNCTION public.promovendedora_perfil(p_actor uuid, p_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record; v_suc jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select pr.id, pr.nombre, pr.telefono, pr.estatus, pr.zona_id, z.nombre as zona, pr.supervisora_id, sp.nombre as supervisora
    into p from public.promovendedoras pr left join public.zonas z on z.id = pr.zona_id left join public.supervisoras sp on sp.id = pr.supervisora_id where pr.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena, 'zonaId', s.zona_id, 'zona', zs.nombre) order by s.nombre), '[]'::jsonb) into v_suc
    from (select distinct sucursal_id from public.promovendedora_sucursal where promovendedora_id = p_id and estatus = 'activa') x
    join public.sucursales s on s.id = x.sucursal_id left join public.zonas zs on zs.id = s.zona_id;
  return jsonb_build_object('ok', true,
    'promovendedora', jsonb_build_object('id', p.id, 'nombre', p.nombre, 'telefono', p.telefono, 'estatus', p.estatus, 'zonaId', p.zona_id, 'zona', p.zona, 'supervisoraId', p.supervisora_id, 'supervisora', p.supervisora),
    'sucursales', v_suc,
    'permisos', jsonb_build_object('ventas', 'ventas.ver' = any (a.permisos), 'visitas', 'promovendedoras.visitas' = any (a.permisos), 'gestionar', 'promovendedoras.gestionar' = any (a.permisos)));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_perfil(p_actor uuid, p_id text) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_perfil(p_actor uuid, p_id text) to service_role;


set check_function_bodies = false;

-- public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date)
CREATE OR REPLACE FUNCTION public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record;
  v_tz constant text := 'America/Mexico_City';
  v_dias integer; v_pd date; v_ph date;
  v_ini timestamptz; v_fin timestamptz; v_ini_p timestamptz; v_fin_p timestamptz;
  v_prev jsonb; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) or not ('ventas.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into p from public.promovendedoras where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 365 then return jsonb_build_object('ok', false, 'error', 'rango_invalido'); end if;

  v_dias := p_hasta - p_desde + 1; v_pd := p_desde - v_dias; v_ph := p_desde - 1;
  v_ini := p_desde::timestamp at time zone v_tz;  v_fin := (p_hasta + 1)::timestamp at time zone v_tz;
  v_ini_p := v_pd::timestamp at time zone v_tz;   v_fin_p := p_desde::timestamp at time zone v_tz;

  select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(t.monto_total), 0),
                            'piezas', coalesce(sum((select sum(ti.cantidad) from public.ticket_item ti where ti.ticket_id = t.id)), 0))
    into v_prev from public.tickets t where t.promovendedora_id = p_id and t.creado_el >= v_ini_p and t.creado_el < v_fin_p;

  with tk0 as (
         select t.id, t.creado_el, (t.creado_el at time zone v_tz)::date as dia, (t.creado_el at time zone v_tz)::time as hora,
                t.monto_total, t.sucursal_id, t.url_imagen, s.nombre as sucursal
           from public.tickets t left join public.sucursales s on s.id = t.sucursal_id
          where t.promovendedora_id = p_id and t.creado_el >= v_ini and t.creado_el < v_fin),
       it as (
         select ti.ticket_id, ti.nombre, ti.sku, ti.cantidad, ti.precio_total, coalesce(nullif(btrim(ti.marca_tipo), ''), 'Sin clasificar') as marca
           from public.ticket_item ti where ti.ticket_id in (select id from tk0)),
       pz as (select ticket_id, sum(cantidad) as piezas from it group by ticket_id),
       tk as (
         select k.*, coalesce(pz.piezas, 0) as piezas,
                case
                  when k.sucursal_id is null then 'sin_sucursal'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id = k.sucursal_id and k.hora between v.hora_inicio and v.hora_fin) then 'en_visita'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id <> k.sucursal_id and k.hora between v.hora_inicio and v.hora_fin) then 'otra_sucursal'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia and v.sucursal_id = k.sucursal_id) then 'horario_distinto'
                  when exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha = k.dia) then 'otra_sucursal'
                  else 'sin_visita' end as categoria
           from tk0 k left join pz on pz.ticket_id = k.id)
  select jsonb_build_object(
    'actual', (select jsonb_build_object('tickets', count(*), 'monto', coalesce(sum(monto_total), 0), 'piezas', coalesce(sum(piezas), 0)) from tk),
    'serie', (select coalesce(jsonb_agg(jsonb_build_object('fecha', d::date, 'tickets', coalesce(x.n, 0), 'monto', coalesce(x.m, 0), 'piezas', coalesce(x.z, 0)) order by d), '[]'::jsonb)
                from generate_series(p_desde, p_hasta, interval '1 day') d
                left join (select dia, count(*) as n, sum(monto_total) as m, sum(piezas) as z from tk group by dia) x on x.dia = d::date),
    'porHora', (select coalesce(jsonb_agg(jsonb_build_object('hora', h, 'tickets', n, 'monto', m) order by h), '[]'::jsonb)
                  from (select extract(hour from hora)::int as h, count(*) as n, sum(monto_total) as m from tk group by 1) q),
    'porDiaSemana', (select coalesce(jsonb_agg(jsonb_build_object('dia', d, 'tickets', n, 'monto', m) order by d), '[]'::jsonb)
                       from (select extract(isodow from dia)::int as d, count(*) as n, sum(monto_total) as m from tk group by 1) q),
    'porSucursal', (select coalesce(jsonb_agg(jsonb_build_object('sucursalId', sid, 'sucursal', nom, 'tickets', n, 'monto', m, 'piezas', z) order by m desc, nom), '[]'::jsonb)
                      from (select sucursal_id as sid, coalesce(sucursal, 'Sin sucursal') as nom, count(*) as n, sum(monto_total) as m, sum(piezas) as z from tk group by 1, 2) q),
    'porMarca', (select coalesce(jsonb_agg(jsonb_build_object('marca', marca, 'piezas', z, 'monto', m) order by m desc), '[]'::jsonb)
                   from (select marca, sum(cantidad) as z, sum(precio_total) as m from it group by 1) q),
    'topProductos', (select coalesce(jsonb_agg(jsonb_build_object('nombre', nombre, 'sku', sku, 'marca', marca, 'piezas', z, 'monto', m) order by z desc, m desc, nombre), '[]'::jsonb)
                       from (select nombre, max(sku) as sku, min(marca) as marca, sum(cantidad) as z, sum(precio_total) as m from it group by nombre order by sum(cantidad) desc, sum(precio_total) desc, nombre limit 10) q),
    'categorias', (select jsonb_build_object(
        'en_visita',        jsonb_build_object('tickets', count(*) filter (where categoria = 'en_visita'),        'monto', coalesce(sum(monto_total) filter (where categoria = 'en_visita'), 0)),
        'otra_sucursal',    jsonb_build_object('tickets', count(*) filter (where categoria = 'otra_sucursal'),    'monto', coalesce(sum(monto_total) filter (where categoria = 'otra_sucursal'), 0)),
        'horario_distinto', jsonb_build_object('tickets', count(*) filter (where categoria = 'horario_distinto'), 'monto', coalesce(sum(monto_total) filter (where categoria = 'horario_distinto'), 0)),
        'sin_visita',       jsonb_build_object('tickets', count(*) filter (where categoria = 'sin_visita'),       'monto', coalesce(sum(monto_total) filter (where categoria = 'sin_visita'), 0)),
        'sin_sucursal',     jsonb_build_object('tickets', count(*) filter (where categoria = 'sin_sucursal'),     'monto', coalesce(sum(monto_total) filter (where categoria = 'sin_sucursal'), 0))) from tk),
    'visitas', (select jsonb_build_object('programadas', count(*),
                  'conVenta', count(*) filter (where exists (select 1 from tk where tk.dia = v.fecha and tk.sucursal_id = v.sucursal_id and tk.hora between v.hora_inicio and v.hora_fin)))
                  from public.promovendedora_visitas v where v.promovendedora_id = p_id and v.fecha between p_desde and p_hasta),
    'ticketsTotal', (select count(*) from tk),
    'tickets', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', x.id, 'fecha', x.dia, 'hora', left(x.hora::text, 5), 'monto', x.monto_total, 'piezas', x.piezas, 'sucursalId', x.sucursal_id, 'sucursal', x.sucursal,
                  'categoria', x.categoria, 'urlImagen', x.url_imagen,
                  'items', (select coalesce(jsonb_agg(jsonb_build_object('nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precioTotal', i.precio_total, 'marca', i.marca) order by i.nombre), '[]'::jsonb) from it i where i.ticket_id = x.id),
                  'visitasDelDia', (select coalesce(jsonb_agg(jsonb_build_object('sucursal', s2.nombre, 'desde', left(v.hora_inicio::text, 5), 'hasta', left(v.hora_fin::text, 5)) order by v.hora_inicio), '[]'::jsonb)
                                      from public.promovendedora_visitas v join public.sucursales s2 on s2.id = v.sucursal_id where v.promovendedora_id = p_id and v.fecha = x.dia)
                ) order by x.creado_el desc), '[]'::jsonb) from (select * from tk order by creado_el desc limit 300) x)
  ) into v_res;

  return jsonb_build_object('ok', true,
    'promovendedora', jsonb_build_object('id', p.id, 'nombre', p.nombre),
    'periodo', jsonb_build_object('desde', p_desde, 'hasta', p_hasta, 'dias', v_dias, 'previoDesde', v_pd, 'previoHasta', v_ph),
    'previo', v_prev) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date) from public, anon, authenticated, service_role;
grant execute on function public.promovendedora_resumen(p_actor uuid, p_id text, p_desde date, p_hasta date) to service_role;


set check_function_bodies = false;

-- public.promovendedoras_uso()
CREATE OR REPLACE FUNCTION public.promovendedoras_uso()
 RETURNS TABLE(promovendedora_id text, tickets bigint, ultimo_ticket timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.promovendedora_id::text, count(*)::bigint, max(t.creado_el)
    from public.tickets t
   where t.promovendedora_id is not null
   group by t.promovendedora_id;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.promovendedoras_uso() from public, anon, authenticated, service_role;
grant execute on function public.promovendedoras_uso() to service_role;


set check_function_bodies = false;

-- public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v      public.ticket_item%rowtype;
  v_act  text;
  v_tipo text;
begin
  if p_marca is null or p_marca not in ('Seasons', 'Externa') then
    return jsonb_build_object('ok', false, 'error', 'marca_invalida');
  end if;
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;

  -- bloquea el artículo hasta terminar: dos personas no pueden cambiarlo a la vez
  select * into v from public.ticket_item where id = p_item_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  v_act := nullif(btrim(coalesce(v.marca_tipo, '')), '');

  -- alguien lo cambió mientras el usuario lo veía
  if lower(coalesce(v_act, '')) <> lower(coalesce(nullif(btrim(coalesce(p_esperado, '')), ''), '')) then
    return jsonb_build_object('ok', false, 'error', 'conflicto', 'actual', v_act);
  end if;

  -- qué tipo de cambio es (null = no hay cambio real)
  v_tipo := case
    when lower(coalesce(v_act, '')) = lower(p_marca) then null                    -- ya tiene esa clasificación
    when p_marca = 'Seasons' and v_act is null       then 'sin_clasificar_a_seasons'
    when p_marca = 'Seasons'                          then 'externa_a_seasons'
    when v_act is null                                then 'sin_clasificar_a_externa'
    when lower(v_act) = 'seasons'                     then 'seasons_a_externa'
    else null                                                                      -- ya era externo con otra etiqueta
  end;

  if v_tipo is null then
    return jsonb_build_object(
      'ok', true, 'cambio', false,
      'item', jsonb_build_object('id', v.id, 'marca_tipo', v.marca_tipo, 'clasificado', v.clasificado, 'clasificacion_manual', v.clasificacion_manual)
    );
  end if;

  update public.ticket_item
     set marca_tipo = p_marca, clasificado = true, clasificacion_manual = true
   where id = v.id;

  insert into public.ticket_item_bitacora (
    ticket_item_id, ticket_id, nombre_item, sku, tipo_cambio, valor_anterior, valor_nuevo,
    usuario_id, usuario_email, usuario_nombre, usuario_rol
  ) values (
    v.id, v.ticket_id, v.nombre, v.sku, v_tipo, v.marca_tipo, p_marca,
    p_usuario, p_email, p_nombre, p_rol
  );

  return jsonb_build_object(
    'ok', true, 'cambio', true, 'tipoCambio', v_tipo,
    'item', jsonb_build_object('id', v.id, 'marca_tipo', p_marca, 'clasificado', true, 'clasificacion_manual', true)
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.reclasificar_ticket_item(p_item_id bigint, p_marca text, p_esperado text, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;


set check_function_bodies = false;

-- public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_maximo        constant integer := 200;
  v_item          record;
  v_res           jsonb;
  v_cambios       integer := 0;
  v_sin_cambio    integer := 0;
  v_conflictos    jsonb := '[]'::jsonb;
  v_no_encontrados jsonb := '[]'::jsonb;
  v_items         jsonb := '[]'::jsonb;
begin
  if p_marca is null or p_marca not in ('Seasons', 'Externa') then
    return jsonb_build_object('ok', false, 'error', 'marca_invalida');
  end if;
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    return jsonb_build_object('ok', false, 'error', 'sin_articulos');
  end if;
  if jsonb_array_length(p_items) > c_maximo then
    return jsonb_build_object('ok', false, 'error', 'demasiados_articulos');
  end if;

  for v_item in
    select (e ->> 'id')::bigint as id, nullif(e ->> 'esperado', '') as esperado
      from jsonb_array_elements(p_items) e
     order by 1
  loop
    -- el artículo debe pertenecer al ticket
    if not exists (select 1 from public.ticket_item where id = v_item.id and ticket_id = p_ticket_id) then
      v_no_encontrados := v_no_encontrados || to_jsonb(v_item.id);
      continue;
    end if;

    v_res := public.reclasificar_ticket_item(v_item.id, p_marca, v_item.esperado, p_usuario, p_email, p_nombre, p_rol);

    if (v_res ->> 'ok')::boolean then
      if (v_res ->> 'cambio')::boolean then
        v_cambios := v_cambios + 1;
      else
        v_sin_cambio := v_sin_cambio + 1;
      end if;
      v_items := v_items || jsonb_build_array(v_res -> 'item');
    elsif v_res ->> 'error' = 'conflicto' then
      v_conflictos := v_conflictos || jsonb_build_array(jsonb_build_object('id', v_item.id, 'actual', v_res -> 'actual'));
    else
      v_no_encontrados := v_no_encontrados || to_jsonb(v_item.id);
    end if;
  end loop;

  return jsonb_build_object(
    'ok', true,
    'cambios', v_cambios,
    'sinCambio', v_sin_cambio,
    'conflictos', v_conflictos,
    'noEncontrados', v_no_encontrados,
    'items', v_items
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.reclasificar_ticket_items(p_ticket_id bigint, p_marca text, p_items jsonb, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;


set check_function_bodies = false;

-- public.rls_auto_enable()
CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rls_auto_enable() from public, anon, authenticated, service_role;
grant execute on function public.rls_auto_enable() to public;
grant execute on function public.rls_auto_enable() to anon;
grant execute on function public.rls_auto_enable() to authenticated;
grant execute on function public.rls_auto_enable() to service_role;


set check_function_bodies = false;

-- public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[])
CREATE OR REPLACE FUNCTION public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a      record;
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_desc   text := nullif(btrim(coalesce(p_descripcion, '')), '');
  v_perm   text[];
  v_malos  text[];
  v_id     uuid;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  if char_length(v_nombre) < 2 or char_length(v_nombre) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if char_length(coalesce(v_desc, '')) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;

  v_perm := coalesce((select array_agg(distinct x order by x) from unnest(coalesce(p_permisos, '{}'::text[])) x), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_perm) x where not exists (select 1 from public.permisos where clave = x);
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'permiso_invalido', 'detalle', to_jsonb(v_malos)); end if;
  select array_agg(x) into v_malos from unnest(v_perm) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder', 'detalle', to_jsonb(v_malos)); end if;

  if exists (select 1 from public.roles where lower(nombre) = lower(v_nombre)) then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado'); end if;

  insert into public.roles (nombre, descripcion, creado_por) values (v_nombre, v_desc, p_actor) returning id into v_id;
  insert into public.rol_permisos (rol_id, permiso_clave) select v_id, unnest(v_perm);
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_creado', 'rol', v_id::text, v_nombre, jsonb_build_object('descripcion', v_desc, 'permisos', to_jsonb(v_perm)));

  return jsonb_build_object('ok', true, 'id', v_id);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[]) from public, anon, authenticated, service_role;
grant execute on function public.rol_crear(p_actor uuid, p_nombre text, p_descripcion text, p_permisos text[]) to service_role;


set check_function_bodies = false;

-- public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a          record;
  v_rol        record;
  v_cambios    jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_actuales   text[];
  v_nuevos     text[];
  v_malos      text[];
  v_agregados  text[];
  v_quitados   text[];
  v_nombre     text;
  v_desc       text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;
  if jsonb_typeof(v_cambios) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;

  select * into v_rol from public.roles where id = p_rol_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if v_rol.es_sistema then return jsonb_build_object('ok', false, 'error', 'rol_sistema'); end if;
  if v_rol.id = v_a.rol_id then return jsonb_build_object('ok', false, 'error', 'rol_propio'); end if;

  v_actuales := coalesce((select array_agg(permiso_clave order by permiso_clave) from public.rol_permisos where rol_id = v_rol.id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_actuales) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_rol', 'detalle', to_jsonb(v_malos)); end if;

  -- nombre
  v_nombre := v_rol.nombre;
  if v_cambios ? 'nombre' then
    v_nombre := btrim(coalesce(v_cambios ->> 'nombre', ''));
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    if exists (select 1 from public.roles where lower(nombre) = lower(v_nombre) and id <> v_rol.id) then
      return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
    end if;
  end if;

  -- descripción
  v_desc := v_rol.descripcion;
  if v_cambios ? 'descripcion' then
    v_desc := nullif(btrim(coalesce(v_cambios ->> 'descripcion', '')), '');
    if char_length(coalesce(v_desc, '')) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  end if;

  -- permisos
  v_nuevos := v_actuales;
  if v_cambios ? 'permisos' then
    if jsonb_typeof(v_cambios -> 'permisos') <> 'array' then return jsonb_build_object('ok', false, 'error', 'permiso_invalido'); end if;
    v_nuevos := coalesce((select array_agg(distinct x order by x) from jsonb_array_elements_text(v_cambios -> 'permisos') x), '{}'::text[]);
    select array_agg(x) into v_malos from unnest(v_nuevos) x where not exists (select 1 from public.permisos where clave = x);
    if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'permiso_invalido', 'detalle', to_jsonb(v_malos)); end if;
    select array_agg(x) into v_malos from unnest(v_nuevos) x where not (x = any (v_a.permisos));
    if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder', 'detalle', to_jsonb(v_malos)); end if;
  end if;

  v_agregados := coalesce((select array_agg(x order by x) from unnest(v_nuevos) x where not (x = any (v_actuales))), '{}'::text[]);
  v_quitados  := coalesce((select array_agg(x order by x) from unnest(v_actuales) x where not (x = any (v_nuevos))), '{}'::text[]);

  if v_nombre = v_rol.nombre and v_desc is not distinct from v_rol.descripcion and cardinality(v_agregados) = 0 and cardinality(v_quitados) = 0 then
    return jsonb_build_object('ok', true, 'sinCambios', true);
  end if;

  update public.roles set nombre = v_nombre, descripcion = v_desc, actualizado_el = now() where id = v_rol.id;
  delete from public.rol_permisos where rol_id = v_rol.id and permiso_clave = any (v_quitados);
  insert into public.rol_permisos (rol_id, permiso_clave) select v_rol.id, unnest(v_agregados);
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_editado', 'rol', v_rol.id::text, v_nombre,
          jsonb_build_object(
            'antes',      jsonb_build_object('nombre', v_rol.nombre, 'descripcion', v_rol.descripcion),
            'despues',    jsonb_build_object('nombre', v_nombre, 'descripcion', v_desc),
            'agregados',  to_jsonb(v_agregados),
            'quitados',   to_jsonb(v_quitados)));

  return jsonb_build_object('ok', true, 'sinCambios', false, 'agregados', to_jsonb(v_agregados), 'quitados', to_jsonb(v_quitados));
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_duplicado');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.rol_editar(p_actor uuid, p_rol_id uuid, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.rol_eliminar(p_actor uuid, p_rol_id uuid)
CREATE OR REPLACE FUNCTION public.rol_eliminar(p_actor uuid, p_rol_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a        record;
  v_rol      record;
  v_actuales text[];
  v_malos    text[];
  v_n        integer;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));

  select * into v_a from public._actor_acceso(p_actor);
  if not found or not v_a.activo or not ('roles.gestionar' = any (v_a.permisos)) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  select * into v_rol from public.roles where id = p_rol_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if v_rol.es_sistema then return jsonb_build_object('ok', false, 'error', 'rol_sistema'); end if;
  if v_rol.id = v_a.rol_id then return jsonb_build_object('ok', false, 'error', 'rol_propio'); end if;

  v_actuales := coalesce((select array_agg(permiso_clave order by permiso_clave) from public.rol_permisos where rol_id = v_rol.id), '{}'::text[]);
  select array_agg(x) into v_malos from unnest(v_actuales) x where not (x = any (v_a.permisos));
  if v_malos is not null then return jsonb_build_object('ok', false, 'error', 'sin_poder_sobre_rol', 'detalle', to_jsonb(v_malos)); end if;

  select count(*) into v_n from public.perfiles where rol_id = v_rol.id;
  if v_n > 0 then return jsonb_build_object('ok', false, 'error', 'con_usuarios', 'detalle', v_n); end if;

  delete from public.roles where id = v_rol.id;   -- sus permisos se borran en cascada
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, v_a.nombre, v_a.email, 'rol_eliminado', 'rol', v_rol.id::text, v_rol.nombre,
          jsonb_build_object('descripcion', v_rol.descripcion, 'permisos', to_jsonb(v_actuales)));

  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.rol_eliminar(p_actor uuid, p_rol_id uuid) from public, anon, authenticated, service_role;
grant execute on function public.rol_eliminar(p_actor uuid, p_rol_id uuid) to service_role;


set check_function_bodies = false;

-- public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb)
CREATE OR REPLACE FUNCTION public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_n text := public._cat_nombre(p_nombre); v_d text := nullif(btrim(coalesce(p_descripcion, '')), ''); v_pred jsonb; v_id bigint;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if v_n is null or char_length(v_n) not between 2 and 80 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if v_d is not null and char_length(v_d) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  if p_reglas is null or jsonb_typeof(p_reglas) <> 'array' or jsonb_array_length(p_reglas) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_reglas'); end if;
  v_pred := public._segmento_predicado(p_reglas, p_modo);
  if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  if exists (select 1 from public.segmentos_cliente where lower(nombre) = lower(v_n)) then return jsonb_build_object('ok', false, 'error', 'nombre_repetido'); end if;
  if (select count(*) from public.segmentos_cliente) >= 60 then return jsonb_build_object('ok', false, 'error', 'demasiados_segmentos'); end if;
  insert into public.segmentos_cliente (nombre, descripcion, modo, reglas, creado_por, actualizado_por) values (v_n, v_d, p_modo, p_reglas, p_actor, p_actor) returning id into v_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_creado', 'segmento', v_id::text, v_n, jsonb_build_object('modo', p_modo, 'reglas', p_reglas));
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb) from public, anon, authenticated, service_role;
grant execute on function public.segmento_crear(p_actor uuid, p_nombre text, p_descripcion text, p_modo text, p_reglas jsonb) to service_role;


set check_function_bodies = false;

-- public.segmento_detalle(p_actor uuid, p_id bigint, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text)
CREATE OR REPLACE FUNCTION public.segmento_detalle(p_actor uuid, p_id bigint, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; s record; v_ev jsonb; v_seg jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select sc.*, coalesce(pc.nombre, pc.email) as por into s from public.segmentos_cliente sc left join public.perfiles pc on pc.id = coalesce(sc.actualizado_por, sc.creado_por) where sc.id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  v_seg := jsonb_build_object('id', s.id, 'nombre', s.nombre, 'descripcion', s.descripcion, 'modo', s.modo, 'reglas', s.reglas, 'creadoEl', s.creado_el, 'actualizadoEl', s.actualizado_el, 'actualizadoPor', s.por);
  v_ev := public.segmento_evaluar(p_actor, s.reglas, s.modo, p_limite, p_desplazamiento, p_orden, p_direccion, p_texto);
  if not (v_ev ->> 'ok')::boolean then
    -- con condiciones que ya no existen (p. ej. las de categorías de producto) no se puede calcular quiénes están; el segmento se abre igual para poder corregirlo o borrarlo
    if v_ev ->> 'error' = 'regla_invalida' then
      return jsonb_build_object('ok', true, 'segmento', v_seg, 'invalido', jsonb_build_object('indice', v_ev -> 'indice', 'campo', v_ev -> 'campo'),
        'totalClientes', (select count(*) from public._clientes_base(a.todas, a.zonas)),
        'resumen', jsonb_build_object('miembros', 0, 'conCorreo', 0, 'conTelefono', 0, 'conCompras', 0, 'gastoTotal', 0, 'comprasTotal', 0),
        'porZona', '[]'::jsonb, 'total', 0, 'miembros', '[]'::jsonb);
    end if;
    return v_ev;
  end if;
  return v_ev || jsonb_build_object('segmento', v_seg);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_detalle(p_actor uuid, p_id bigint, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text) from public, anon, authenticated, service_role;
grant execute on function public.segmento_detalle(p_actor uuid, p_id bigint, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text) to service_role;


set check_function_bodies = false;

-- public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; t record; c jsonb := coalesce(p_cambios, '{}'::jsonb); v_n text; v_d text; v_modo text; v_reglas jsonb; v_pred jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.segmentos_cliente where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  v_n := t.nombre; v_d := t.descripcion; v_modo := t.modo; v_reglas := t.reglas;
  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') <> 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_n := public._cat_nombre(c ->> 'nombre');
    if v_n is null or char_length(v_n) not between 2 and 80 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    if exists (select 1 from public.segmentos_cliente x where lower(x.nombre) = lower(v_n) and x.id <> p_id) then return jsonb_build_object('ok', false, 'error', 'nombre_repetido'); end if;
  end if;
  if c ? 'descripcion' then
    if coalesce(jsonb_typeof(c -> 'descripcion'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
    v_d := nullif(btrim(coalesce(c ->> 'descripcion', '')), '');
    if v_d is not null and char_length(v_d) > 300 then return jsonb_build_object('ok', false, 'error', 'descripcion_invalida'); end if;
  end if;
  if c ? 'modo' then v_modo := case when jsonb_typeof(c -> 'modo') = 'string' then c ->> 'modo' end; end if;
  if c ? 'reglas' then v_reglas := c -> 'reglas'; end if;
  if (c ? 'modo' or c ? 'reglas') then
    if v_reglas is null or jsonb_typeof(v_reglas) <> 'array' or jsonb_array_length(v_reglas) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_reglas'); end if;
    v_pred := public._segmento_predicado(v_reglas, v_modo);
    if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  end if;
  if v_n = t.nombre and v_d is not distinct from t.descripcion and v_modo = t.modo and v_reglas = t.reglas then return jsonb_build_object('ok', true, 'sinCambios', true); end if;
  update public.segmentos_cliente set nombre = v_n, descripcion = v_d, modo = v_modo, reglas = v_reglas, actualizado_por = p_actor, actualizado_el = now() where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_editado', 'segmento', p_id::text, v_n,
          jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre, 'modo', t.modo, 'reglas', t.reglas), 'despues', jsonb_build_object('nombre', v_n, 'modo', v_modo, 'reglas', v_reglas)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.segmento_editar(p_actor uuid, p_id bigint, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.segmento_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.segmento_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; t record;
begin
  perform pg_advisory_xact_lock(hashtext('segmentos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.gestionar' = any (a.permisos)) or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.segmentos_cliente where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  delete from public.segmentos_cliente where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'segmento_eliminado', 'segmento', p_id::text, t.nombre, jsonb_build_object('modo', t.modo, 'reglas', t.reglas));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.segmento_eliminar(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.segmento_evaluar(p_actor uuid, p_reglas jsonb, p_modo text, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text)
CREATE OR REPLACE FUNCTION public.segmento_evaluar(p_actor uuid, p_reglas jsonb, p_modo text, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; v_pred jsonb;
  v_lim integer := least(greatest(coalesce(p_limite, 10), 1), 100);
  v_off integer := greatest(coalesce(p_desplazamiento, 0), 0);
  v_col text := case lower(coalesce(p_orden, '')) when 'nombre' then 'nombre' when 'compras' then 'compras' when 'total' then 'monto' when 'ultima' then 'ultima' when 'zona' then 'zona' else 'creado_el' end;
  v_dir text := case lower(coalesce(p_direccion, '')) when 'asc' then 'asc' else 'desc' end;
  v_txt text := nullif(btrim(coalesce(p_texto, '')), '');
  v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if p_reglas is not null and jsonb_typeof(p_reglas) = 'array' and jsonb_array_length(p_reglas) = 0 then return jsonb_build_object('ok', false, 'error', 'sin_reglas'); end if;
  if v_txt is not null and char_length(v_txt) > 100 then return jsonb_build_object('ok', false, 'error', 'texto_invalido'); end if;
  v_pred := public._segmento_predicado(p_reglas, p_modo);
  if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  if v_txt is not null then v_txt := replace(replace(replace(v_txt, '\', '\\'), '%', '\%'), '_', '\_'); end if;

  execute format($q$
    with b as (select * from public._clientes_base($1, $2)),
         s as (select * from b where %s),
         f as (select * from s where ($5::text is null or s.nombre ilike '%%' || $5 || '%%' escape '\' or coalesce(s.correo, '') ilike '%%' || $5 || '%%' escape '\' or coalesce(s.telefono, '') ilike '%%' || $5 || '%%' escape '\'))
    select jsonb_build_object(
      'totalClientes', (select count(*) from b),
      'resumen', (select jsonb_build_object('miembros', count(*), 'conCorreo', count(*) filter (where correo_valido), 'conTelefono', count(*) filter (where tiene_tel), 'conCompras', count(*) filter (where compras > 0),
                                            'gastoTotal', coalesce(sum(monto), 0), 'comprasTotal', coalesce(sum(compras), 0)) from s),
      'porZona', (select coalesce(jsonb_agg(jsonb_build_object('zona', zn, 'miembros', n) order by n desc, zn), '[]'::jsonb) from (select coalesce(zona, 'Sin zona') as zn, count(*) as n from s group by 1) q),
      'total', (select count(*) from f),
      'miembros', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'nombre', o.nombre, 'telefono', o.telefono, 'correo', o.correo, 'codigoPostal', o.codigo_postal, 'colonia', o.colonia, 'creadoEl', o.creado_el,
                                        'zona', o.zona, 'promovendedora', o.promo, 'compras', o.compras, 'totalGastado', o.monto, 'ultimaCompra', o.ultima, 'primeraCompra', o.primera, 'sucursalFavorita', o.sucursal_fav,
                                        'correoValido', o.correo_valido,
                                        'productos', pr.r -> 'productos', 'productosTotal', pr.r -> 'total') order by o.rn), '[]'::jsonb)
                     from (select f.*, row_number() over (order by f.%I %s nulls last, f.id) as rn from f) o cross join lateral (select public._productos_resumen(o.id) as r) pr where o.rn > $3 and o.rn <= $3 + $4))
  $q$, v_pred ->> 'sql', v_col, v_dir) into v_res using a.todas, a.zonas, v_off, v_lim, v_txt;
  return jsonb_build_object('ok', true) || v_res;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_evaluar(p_actor uuid, p_reglas jsonb, p_modo text, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text) from public, anon, authenticated, service_role;
grant execute on function public.segmento_evaluar(p_actor uuid, p_reglas jsonb, p_modo text, p_limite integer, p_desplazamiento integer, p_orden text, p_direccion text, p_texto text) to service_role;


set check_function_bodies = false;

-- public.segmento_exportar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.segmento_exportar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; s record; v_pred jsonb; v_n bigint; v_res jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) or not ('clientes.exportar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into s from public.segmentos_cliente where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  v_pred := public._segmento_predicado(s.reglas, s.modo);
  if not (v_pred ->> 'ok')::boolean then return v_pred; end if;
  execute format('select count(*) from public._clientes_base($1, $2) b where %s', v_pred ->> 'sql') into v_n using a.todas, a.zonas;
  if v_n > 100000 then return jsonb_build_object('ok', false, 'error', 'demasiados_miembros'); end if;
  execute format($q$
    select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'nombre', b.nombre, 'telefono', b.telefono, 'correo', b.correo, 'codigoPostal', b.codigo_postal, 'colonia', b.colonia, 'creadoEl', b.creado_el,
                                                 'zona', b.zona, 'promovendedora', b.promo, 'compras', b.compras, 'totalGastado', b.monto, 'ultimaCompra', b.ultima, 'primeraCompra', b.primera,
                                                 'sucursalFavorita', b.sucursal_fav) order by b.creado_el desc, b.id desc), '[]'::jsonb)
      from public._clientes_base($1, $2) b where %s $q$, v_pred ->> 'sql') into v_res using a.todas, a.zonas;
  return jsonb_build_object('ok', true, 'nombre', s.nombre, 'clientes', v_res);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmento_exportar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.segmento_exportar(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.segmentos_catalogo(p_actor uuid)
CREATE OR REPLACE FUNCTION public.segmentos_catalogo(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record; v_col jsonb; v_tot bigint;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select count(*), coalesce((select jsonb_agg(c order by n desc, c) from (select mode() within group (order by btrim(b2.colonia)) as c, count(*) as n from public._clientes_base(a.todas, a.zonas) b2 where b2.colonia_n is not null group by b2.colonia_n order by count(*) desc, min(b2.colonia) limit 500) q), '[]'::jsonb)
    into v_tot, v_col from public._clientes_base(a.todas, a.zonas);
  return jsonb_build_object('ok', true, 'totalClientes', v_tot, 'colonias', v_col,
    'zonas', (select coalesce(jsonb_agg(jsonb_build_object('id', z.id, 'nombre', z.nombre) order by z.nombre), '[]'::jsonb) from public.zonas z),
    'sucursales', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'zonaId', s.zona_id, 'cadena', s.cadena) order by s.nombre), '[]'::jsonb) from public.sucursales s),
    'cadenas', (select coalesce(jsonb_agg(c order by c), '[]'::jsonb) from (select distinct btrim(s.cadena) as c from public.sucursales s where nullif(btrim(s.cadena), '') is not null) q),
    'yo', jsonb_build_object('puedeGestionar', ('segmentos.gestionar' = any (a.permisos)) and a.todas, 'puedeExportar', 'clientes.exportar' = any (a.permisos), 'todasLasZonas', a.todas));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmentos_catalogo(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.segmentos_catalogo(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public.segmentos_listar(p_actor uuid)
CREATE OR REPLACE FUNCTION public.segmentos_listar(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; s record; v_sel text := ''; v_pred jsonb; v_res jsonb; v_stats jsonb; v_segs jsonb := '[]'::jsonb; i integer := 0; v_n integer;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('segmentos.ver' = any (a.permisos)) or not ('clientes.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  for s in select * from public.segmentos_cliente order by lower(nombre) loop
    v_pred := public._segmento_predicado(s.reglas, s.modo);
    v_sel := v_sel || ', ' || case when (v_pred ->> 'ok')::boolean
      then format('jsonb_build_object(''miembros'', count(*) filter (where %1$s), ''conCorreo'', count(*) filter (where (%1$s) and b.correo_valido), ''conTelefono'', count(*) filter (where (%1$s) and b.tiene_tel), ''gastoTotal'', coalesce(sum(b.monto) filter (where %1$s), 0))', v_pred ->> 'sql')
      else 'null::jsonb' end;
  end loop;
  select count(*) into v_n from public.segmentos_cliente;
  if v_n = 0 then
    select jsonb_build_object('total', count(*), 'segmentos', '[]'::jsonb) into v_res from public._clientes_base(a.todas, a.zonas);
  else
    execute 'select jsonb_build_object(''total'', count(*), ''segmentos'', jsonb_build_array(' || substr(v_sel, 3) || ')) from public._clientes_base($1, $2) b' into v_res using a.todas, a.zonas;
  end if;
  v_stats := v_res -> 'segmentos';
  for s in select sc.*, coalesce(pc.nombre, pc.email) as por from public.segmentos_cliente sc left join public.perfiles pc on pc.id = coalesce(sc.actualizado_por, sc.creado_por) order by lower(sc.nombre) loop
    v_segs := v_segs || jsonb_build_object('id', s.id, 'nombre', s.nombre, 'descripcion', s.descripcion, 'modo', s.modo, 'reglas', s.reglas, 'creadoEl', s.creado_el, 'actualizadoEl', s.actualizado_el, 'actualizadoPor', s.por,
                                           'miembros', coalesce(v_stats -> i -> 'miembros', 'null'::jsonb), 'conCorreo', coalesce(v_stats -> i -> 'conCorreo', 'null'::jsonb),
                                           'conTelefono', coalesce(v_stats -> i -> 'conTelefono', 'null'::jsonb), 'gastoTotal', coalesce(v_stats -> i -> 'gastoTotal', 'null'::jsonb));
    i := i + 1;
  end loop;
  return jsonb_build_object('ok', true, 'totalClientes', v_res -> 'total', 'segmentos', v_segs);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.segmentos_listar(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.segmentos_listar(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public.sellout_commit_sync(expected_rows integer)
CREATE OR REPLACE FUNCTION public.sellout_commit_sync(expected_rows integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE
  v_staging_rows integer;
BEGIN
  -- Validar filas
  SELECT count(*) INTO v_staging_rows FROM public.sellout_liverpool_staging;
  IF v_staging_rows != expected_rows THEN
    RAISE EXCEPTION 'Discrepancia: Deno mandó %, pero llegaron %', expected_rows, v_staging_rows;
  END IF;

  -- EL INTERCAMBIO MÁGICO
  TRUNCATE TABLE public.sellout_liverpool;
  INSERT INTO public.sellout_liverpool SELECT * FROM public.sellout_liverpool_staging;
  TRUNCATE TABLE public.sellout_liverpool_staging;

  -- Log de éxito
  INSERT INTO public.sellout_sync_logs (status, rows_processed) VALUES ('SUCCESS', v_staging_rows);

EXCEPTION WHEN OTHERS THEN
  INSERT INTO public.sellout_sync_logs (status, rows_processed, error_message) VALUES ('FAILED', 0, SQLERRM);
  RAISE;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_commit_sync(expected_rows integer) from public, anon, authenticated, service_role;
grant execute on function public.sellout_commit_sync(expected_rows integer) to service_role;


set check_function_bodies = false;

-- public.sellout_load_batch(payload jsonb)
CREATE OR REPLACE FUNCTION public.sellout_load_batch(payload jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  INSERT INTO public.sellout_liverpool_staging (
    semana_retail, fecha, anio, mes, dia, tienda, zona, modelo, producto, piezas, margen_comercial, venta_bruta, rebaja
  )
  SELECT
    "SemanaRetail", "Fecha", "Año"::smallint, "Mes"::smallint, "Dia"::smallint, 
    "Tienda", "Zona", "Modelo", "Producto", "Piezas"::integer, 
    "MargenComercial"::numeric, "VentaBruta"::numeric, "Rebaja"::numeric
  FROM jsonb_to_recordset(payload) AS x (
    "SemanaRetail" text, "Fecha" text, "Año" text, "Mes" text, "Dia" text,
    "Tienda" text, "Zona" text, "Modelo" text, "Producto" text,
    "Piezas" text, "MargenComercial" text, "VentaBruta" text, "Rebaja" text
  );
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_load_batch(payload jsonb) from public, anon, authenticated, service_role;
grant execute on function public.sellout_load_batch(payload jsonb) to service_role;


set check_function_bodies = false;

-- public.sellout_prep_staging()
CREATE OR REPLACE FUNCTION public.sellout_prep_staging()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  TRUNCATE TABLE public.sellout_liverpool_staging;
END;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sellout_prep_staging() from public, anon, authenticated, service_role;
grant execute on function public.sellout_prep_staging() to service_role;


set check_function_bodies = false;

-- public.sucursal_crear(p_actor uuid, p_datos jsonb)
CREATE OR REPLACE FUNCTION public.sucursal_crear(p_actor uuid, p_datos jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  d        jsonb := coalesce(p_datos, '{}'::jsonb);
  v_nombre text; v_cadena text; v_sell text; v_cp text;
  v_zona   bigint; v_sup bigint;
  v_zn     text; v_sp text;
  v_dup    record;
  v_id     bigint;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  if jsonb_typeof(d) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  if jsonb_typeof(d -> 'nombre') is distinct from 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  v_nombre := regexp_replace(btrim(d ->> 'nombre'), '\s+', ' ', 'g');
  if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;

  if coalesce(jsonb_typeof(d -> 'cadena'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'cadena_invalida'); end if;
  v_cadena := nullif(btrim(coalesce(d ->> 'cadena', '')), '');
  if v_cadena is not null and char_length(v_cadena) > 60 then return jsonb_build_object('ok', false, 'error', 'cadena_invalida'); end if;

  if coalesce(jsonb_typeof(d -> 'nombre_sellout'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'sellout_invalido'); end if;
  v_sell := nullif(btrim(coalesce(d ->> 'nombre_sellout', '')), '');
  if v_sell is not null and char_length(v_sell) > 150 then return jsonb_build_object('ok', false, 'error', 'sellout_invalido'); end if;

  if coalesce(jsonb_typeof(d -> 'codigo_postal'), 'null') not in ('string', 'number', 'null') then return jsonb_build_object('ok', false, 'error', 'codigo_postal_invalido'); end if;
  v_cp := nullif(btrim(coalesce(d ->> 'codigo_postal', '')), '');
  if v_cp is not null and v_cp !~ '^[0-9]{5}$' then return jsonb_build_object('ok', false, 'error', 'codigo_postal_invalido'); end if;

  if jsonb_typeof(d -> 'zona_id') is distinct from 'number' or (d ->> 'zona_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
  v_zona := (d ->> 'zona_id')::bigint;
  select nombre into v_zn from public.zonas where id = v_zona;
  if v_zn is null then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
  if not a.todas and not (v_zona = any (a.zonas)) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  if coalesce(jsonb_typeof(d -> 'supervisora_id'), 'null') = 'null' then v_sup := null;
  else
    if jsonb_typeof(d -> 'supervisora_id') <> 'number' or (d ->> 'supervisora_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;
    v_sup := (d ->> 'supervisora_id')::bigint;
    select nombre into v_sp from public.supervisoras where id = v_sup and estatus = 'activa';
    if v_sp is null then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;
  end if;

  select id, nombre into v_dup from public.sucursales where _cat_clave(nombre) = _cat_clave(v_nombre) limit 1;
  if found then return jsonb_build_object('ok', false, 'error', 'nombre_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;
  if v_sell is not null then
    select id, nombre into v_dup from public.sucursales where nombre_sellout is not null and _cat_clave(nombre_sellout) = _cat_clave(v_sell) limit 1;
    if found then return jsonb_build_object('ok', false, 'error', 'sellout_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;
  end if;

  insert into public.sucursales (nombre, cadena, zona_id, supervisora_id, nombre_sellout, codigo_postal)
  values (v_nombre, v_cadena, v_zona, v_sup, v_sell, v_cp) returning id into v_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'sucursal_creada', 'sucursal', v_id::text, v_nombre,
          jsonb_build_object('cadena', v_cadena, 'zona', v_zn, 'supervisora', v_sp, 'nombreSellout', v_sell, 'codigoPostal', v_cp));
  return jsonb_build_object('ok', true, 'id', v_id);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sucursal_crear(p_actor uuid, p_datos jsonb) from public, anon, authenticated, service_role;
grant execute on function public.sucursal_crear(p_actor uuid, p_datos jsonb) to service_role;


set check_function_bodies = false;

-- public.sucursal_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.sucursal_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  t        record;
  c        jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_nombre text; v_cadena text; v_sell text; v_cp text;
  v_zona   bigint; v_sup bigint;
  v_zn_ant text; v_zn_nue text; v_sp_ant text; v_sp_nue text;
  v_dup    record;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  select * into t from public.sucursales where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (t.zona_id is null or not (t.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  v_nombre := t.nombre; v_cadena := t.cadena; v_sell := t.nombre_sellout; v_cp := t.codigo_postal; v_zona := t.zona_id; v_sup := t.supervisora_id;
  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') is distinct from 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_nombre := regexp_replace(btrim(c ->> 'nombre'), '\s+', ' ', 'g');
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  end if;
  if c ? 'cadena' then
    if coalesce(jsonb_typeof(c -> 'cadena'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'cadena_invalida'); end if;
    v_cadena := nullif(btrim(coalesce(c ->> 'cadena', '')), '');
    if v_cadena is not null and char_length(v_cadena) > 60 then return jsonb_build_object('ok', false, 'error', 'cadena_invalida'); end if;
  end if;
  if c ? 'nombre_sellout' then
    if coalesce(jsonb_typeof(c -> 'nombre_sellout'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'sellout_invalido'); end if;
    v_sell := nullif(btrim(coalesce(c ->> 'nombre_sellout', '')), '');
    if v_sell is not null and char_length(v_sell) > 150 then return jsonb_build_object('ok', false, 'error', 'sellout_invalido'); end if;
  end if;
  if c ? 'codigo_postal' then
    if coalesce(jsonb_typeof(c -> 'codigo_postal'), 'null') not in ('string', 'number', 'null') then return jsonb_build_object('ok', false, 'error', 'codigo_postal_invalido'); end if;
    v_cp := nullif(btrim(coalesce(c ->> 'codigo_postal', '')), '');
    if v_cp is not null and v_cp !~ '^[0-9]{5}$' then return jsonb_build_object('ok', false, 'error', 'codigo_postal_invalido'); end if;
  end if;
  if c ? 'zona_id' then
    if jsonb_typeof(c -> 'zona_id') is distinct from 'number' or (c ->> 'zona_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
    v_zona := (c ->> 'zona_id')::bigint;
    if v_zona is distinct from t.zona_id then
      if not exists (select 1 from public.zonas where id = v_zona) then return jsonb_build_object('ok', false, 'error', 'zona_invalida'); end if;
      if not a.todas and not (v_zona = any (a.zonas)) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
    end if;
  end if;
  if c ? 'supervisora_id' then
    if coalesce(jsonb_typeof(c -> 'supervisora_id'), 'null') = 'null' then v_sup := null;
    else
      if jsonb_typeof(c -> 'supervisora_id') <> 'number' or (c ->> 'supervisora_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;
      v_sup := (c ->> 'supervisora_id')::bigint;
      if v_sup is distinct from t.supervisora_id and not exists (select 1 from public.supervisoras where id = v_sup and estatus = 'activa') then return jsonb_build_object('ok', false, 'error', 'supervisora_invalida'); end if;
    end if;
  end if;

  if v_nombre = t.nombre and v_cadena is not distinct from t.cadena and v_sell is not distinct from t.nombre_sellout and v_cp is not distinct from t.codigo_postal
     and v_zona is not distinct from t.zona_id and v_sup is not distinct from t.supervisora_id then
    return jsonb_build_object('ok', true, 'sinCambios', true);
  end if;

  if _cat_clave(v_nombre) <> _cat_clave(t.nombre) then
    select id, nombre into v_dup from public.sucursales where _cat_clave(nombre) = _cat_clave(v_nombre) and id <> p_id limit 1;
    if found then return jsonb_build_object('ok', false, 'error', 'nombre_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;
  end if;
  if v_sell is not null and v_sell is distinct from t.nombre_sellout then
    select id, nombre into v_dup from public.sucursales where nombre_sellout is not null and _cat_clave(nombre_sellout) = _cat_clave(v_sell) and id <> p_id limit 1;
    if found then return jsonb_build_object('ok', false, 'error', 'sellout_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;
  end if;

  update public.sucursales set nombre = v_nombre, cadena = v_cadena, nombre_sellout = v_sell, codigo_postal = v_cp, zona_id = v_zona, supervisora_id = v_sup where id = p_id;
  select nombre into v_zn_ant from public.zonas where id = t.zona_id;          select nombre into v_zn_nue from public.zonas where id = v_zona;
  select nombre into v_sp_ant from public.supervisoras where id = t.supervisora_id; select nombre into v_sp_nue from public.supervisoras where id = v_sup;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'sucursal_editada', 'sucursal', p_id::text, v_nombre,
          jsonb_build_object('antes',   jsonb_build_object('nombre', t.nombre, 'cadena', t.cadena, 'zona', v_zn_ant, 'supervisora', v_sp_ant, 'nombreSellout', t.nombre_sellout, 'codigoPostal', t.codigo_postal),
                             'despues', jsonb_build_object('nombre', v_nombre, 'cadena', v_cadena, 'zona', v_zn_nue, 'supervisora', v_sp_nue, 'nombreSellout', v_sell, 'codigoPostal', v_cp)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sucursal_editar(p_actor uuid, p_id bigint, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.sucursal_editar(p_actor uuid, p_id bigint, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.sucursal_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.sucursal_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  t      record;
  n_t    bigint; n_a bigint; n_i bigint;
  v_zn   text; v_sp text;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public.sucursales where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (t.zona_id is null or not (t.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  select count(*) into n_t from public.tickets where sucursal_id = p_id or sucursal_secundaria_id = p_id;
  select count(*) into n_a from public.promovendedora_sucursal where sucursal_id = p_id and estatus = 'activa';
  if n_t + n_a > 0 then
    return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre, 'tickets', n_t, 'promovendedoras', n_a));
  end if;

  delete from public.promovendedora_sucursal where sucursal_id = p_id;
  get diagnostics n_i = row_count;
  delete from public.sucursales where id = p_id;
  select nombre into v_zn from public.zonas where id = t.zona_id;
  select nombre into v_sp from public.supervisoras where id = t.supervisora_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'sucursal_eliminada', 'sucursal', p_id::text, t.nombre,
          jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre, 'cadena', t.cadena, 'zona', v_zn, 'supervisora', v_sp, 'nombreSellout', t.nombre_sellout, 'codigoPostal', t.codigo_postal),
                             'asignacionesInactivasEliminadas', n_i));
  return jsonb_build_object('ok', true);
exception
  when foreign_key_violation then return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.sucursal_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.sucursal_eliminar(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone)
CREATE OR REPLACE FUNCTION public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone)
 RETURNS TABLE(aplica boolean, sucursal_id bigint, caso text, fecha date, hora time without time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n       integer;
  v_dia     date;
  v_hora    time;
  v_visitas integer;
  v_suc     bigint;
begin
  v_dia  := (coalesce(p_creado_el, now()) at time zone 'America/Mexico_City')::date;
  v_hora := (coalesce(p_creado_el, now()) at time zone 'America/Mexico_City')::time;

  select count(distinct ps.sucursal_id) into v_n
    from public.promovendedora_sucursal ps
   where ps.promovendedora_id = p_promovendedora and coalesce(ps.estatus, 'activa') = 'activa';
  if v_n < 2 then
    return query select false, null::bigint, 'una_sucursal'::text, v_dia, v_hora;
    return;
  end if;

  -- la visita cuyo horario contiene la hora del ticket (si dos visitas pegadas se tocan justo en la hora, gana la que empieza después)
  select v.sucursal_id into v_suc
    from public.promovendedora_visitas v
   where v.promovendedora_id = p_promovendedora and v.fecha = v_dia and v_hora between v.hora_inicio and v.hora_fin
   order by v.hora_inicio desc
   limit 1;
  if v_suc is not null then
    return query select true, v_suc, 'en_horario'::text, v_dia, v_hora;
    return;
  end if;

  select count(*) into v_visitas from public.promovendedora_visitas v where v.promovendedora_id = p_promovendedora and v.fecha = v_dia;
  if v_visitas = 0 then
    return query select true, null::bigint, 'sin_visita'::text, v_dia, v_hora;
  elsif v_visitas = 1 then
    select v.sucursal_id into v_suc from public.promovendedora_visitas v where v.promovendedora_id = p_promovendedora and v.fecha = v_dia;
    return query select true, v_suc, 'fuera_de_horario_una_visita'::text, v_dia, v_hora;
  else
    return query select true, null::bigint, 'fuera_de_horario_varias_visitas'::text, v_dia, v_hora;
  end if;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone) from public, anon, authenticated, service_role;
grant execute on function public.ticket_calendario_decision(p_promovendedora text, p_creado_el timestamp with time zone) to service_role;


set check_function_bodies = false;

-- public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text)
CREATE OR REPLACE FUNCTION public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v        public.tickets%rowtype;
  v_ant    text;
  v_sec    text;
  v_nueva  text;
  v_tipo   text;
  v_zona   text;
  v_origen text;
begin
  if p_usuario is null then
    return jsonb_build_object('ok', false, 'error', 'usuario_requerido');
  end if;

  -- bloquea el ticket hasta terminar: dos personas no pueden clasificarlo a la vez
  select * into v from public.tickets where id = p_ticket_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  select nombre into v_ant from public.sucursales where id = v.sucursal_id;

  -- alguien lo cambió mientras la persona lo veía
  if v.sucursal_id is distinct from p_esperada then
    return jsonb_build_object('ok', false, 'error', 'conflicto',
      'actual', case when v.sucursal_id is null then null else jsonb_build_object('id', v.sucursal_id, 'nombre', v_ant) end);
  end if;

  if p_sucursal_id is not null then
    select nombre into v_nueva from public.sucursales where id = p_sucursal_id;
    if not found then
      return jsonb_build_object('ok', false, 'error', 'sucursal_no_encontrada');
    end if;
  end if;

  -- qué tipo de cambio es (null = no hay nada que hacer)
  v_tipo := case
    when p_sucursal_id is null and v.sucursal_id is null and v.sucursal_secundaria_id is null then null
    when p_sucursal_id is null                                                                  then 'sin_clasificar'
    when p_sucursal_id = v.sucursal_id and v.sucursal_origen = 'manual' and v.sucursal_secundaria_id is null then null
    when p_sucursal_id = v.sucursal_id                                                          then 'confirmacion'
    else 'cambio'
  end;

  if v_tipo is null then
    select coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada') into v_zona
      from public.tickets t
      left join public.sucursales s1 on s1.id = t.sucursal_id
      left join public.zonas z1 on z1.id = s1.zona_id
      left join public.promovendedoras p on p.id = t.promovendedora_id
      left join public.zonas zp on zp.id = p.zona_id
     where t.id = v.id;
    return jsonb_build_object('ok', true, 'cambio', false,
      'ticket', jsonb_build_object('id', v.id, 'sucursal', case when v.sucursal_id is null then null else jsonb_build_object('id', v.sucursal_id, 'nombre', v_ant) end,
                                   'zona', v_zona, 'origen', v.sucursal_origen));
  end if;

  select nombre into v_sec from public.sucursales where id = v.sucursal_secundaria_id;

  -- 'manual' = una persona decidió; al quitar la sucursal no hay decisión, así que el ticket vuelve a quedar sin clasificar
  v_origen := case when v_tipo = 'sin_clasificar' then null else 'manual' end;

  update public.tickets
     set sucursal_id = p_sucursal_id,
         sucursal_secundaria_id = null,
         sucursal_origen = v_origen,
         sucursal_clasificada_por = case when v_origen is null then null else p_usuario end,
         sucursal_clasificada_el  = case when v_origen is null then null else now() end
   where id = v.id;

  insert into public.ticket_sucursal_bitacora (
    ticket_id, promovendedora_id, tipo_cambio,
    sucursal_anterior_id, sucursal_anterior_nombre, sucursal_secundaria_anterior_id, sucursal_secundaria_anterior_nombre, origen_anterior,
    sucursal_nueva_id, sucursal_nueva_nombre, usuario_id, usuario_email, usuario_nombre, usuario_rol
  ) values (
    v.id, v.promovendedora_id, v_tipo,
    v.sucursal_id, v_ant, v.sucursal_secundaria_id, v_sec, v.sucursal_origen,
    p_sucursal_id, v_nueva, p_usuario, p_email, p_nombre, p_rol
  );

  -- la zona que muestra la plataforma es la de la sucursal; si no tiene, la de la promotora
  select coalesce(nullif(z1.nombre, ''), nullif(zp.nombre, ''), 'Sin zona asignada') into v_zona
    from public.tickets t
    left join public.sucursales s1 on s1.id = t.sucursal_id
    left join public.zonas z1 on z1.id = s1.zona_id
    left join public.promovendedoras p on p.id = t.promovendedora_id
    left join public.zonas zp on zp.id = p.zona_id
   where t.id = v.id;

  return jsonb_build_object('ok', true, 'cambio', true, 'tipoCambio', v_tipo,
    'ticket', jsonb_build_object('id', v.id, 'sucursal', case when p_sucursal_id is null then null else jsonb_build_object('id', p_sucursal_id, 'nombre', v_nueva) end,
                                 'zona', v_zona, 'origen', v_origen));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text) from public, anon, authenticated, service_role;
grant execute on function public.ticket_clasificar_sucursal(p_ticket_id bigint, p_sucursal_id bigint, p_esperada bigint, p_usuario uuid, p_email text, p_nombre text, p_rol text) to service_role;


set check_function_bodies = false;

-- public.ticket_item_bitacora_inmutable()
CREATE OR REPLACE FUNCTION public.ticket_item_bitacora_inmutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'La bitácora de reclasificaciones no se puede modificar ni borrar';
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_item_bitacora_inmutable() from public, anon, authenticated, service_role;
grant execute on function public.ticket_item_bitacora_inmutable() to public;
grant execute on function public.ticket_item_bitacora_inmutable() to anon;
grant execute on function public.ticket_item_bitacora_inmutable() to authenticated;
grant execute on function public.ticket_item_bitacora_inmutable() to service_role;


set check_function_bodies = false;

-- public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date)
CREATE OR REPLACE FUNCTION public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t        record;
  d        record;
  v_suc    bigint;
  v_origen text;
  v_ant    text;
  v_nueva  text;
  v_n      integer := 0;
begin
  for t in
    select * from public.tickets
     where promovendedora_id = p_promovendedora
       and creado_el >= (p_fecha::timestamp at time zone 'America/Mexico_City')
       and creado_el <  ((p_fecha + 1)::timestamp at time zone 'America/Mexico_City')
       and sucursal_origen in ('calendario', 'procesador')
     order by id
       for update
  loop
    select * into d from public.ticket_calendario_decision(t.promovendedora_id, t.creado_el);
    continue when not d.aplica;
    if d.sucursal_id is not null then
      v_suc := d.sucursal_id;                  v_origen := 'calendario';
    else
      v_suc := t.sucursal_procesador_id;       v_origen := 'procesador';   -- el calendario dejó de decidir: vuelve a la sucursal del procesador
    end if;
    continue when v_suc is not distinct from t.sucursal_id and v_origen = t.sucursal_origen;

    select nombre into v_ant   from public.sucursales where id = t.sucursal_id;
    select nombre into v_nueva from public.sucursales where id = v_suc;

    update public.tickets
       set sucursal_id = v_suc,
           sucursal_origen = v_origen,
           sucursal_clasificada_por = null,
           sucursal_clasificada_el = case when v_origen = 'calendario' then now() end
     where id = t.id;

    insert into public.ticket_sucursal_bitacora (
      ticket_id, promovendedora_id, tipo_cambio,
      sucursal_anterior_id, sucursal_anterior_nombre, origen_anterior, sucursal_nueva_id, sucursal_nueva_nombre,
      usuario_nombre, usuario_rol, motivo
    ) values (
      t.id, t.promovendedora_id, case when v_origen = 'calendario' then 'calendario' else 'calendario_sin_visita' end,
      t.sucursal_id, v_ant, t.sucursal_origen, v_suc, v_nueva,
      'Calendario de visitas', 'sistema', 'calendario_editado'
    );
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date) from public, anon, authenticated, service_role;
grant execute on function public.ticket_reevaluar_calendario(p_promovendedora text, p_fecha date) to service_role;


set check_function_bodies = false;

-- public.ticket_sucursal_bitacora_inmutable()
CREATE OR REPLACE FUNCTION public.ticket_sucursal_bitacora_inmutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'La bitácora de sucursales de tickets no se puede modificar ni borrar';
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_sucursal_bitacora_inmutable() from public, anon, authenticated, service_role;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to public;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to anon;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to authenticated;
grant execute on function public.ticket_sucursal_bitacora_inmutable() to service_role;


set check_function_bodies = false;

-- public.ticket_sucursales_opciones(p_ticket_id bigint)
CREATE OR REPLACE FUNCTION public.ticket_sucursales_opciones(p_ticket_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v        public.tickets%rowtype;
  d        record;
  v_quien  text;
  v_cuando timestamptz;
begin
  select * into v from public.tickets where id = p_ticket_id;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'no_encontrado');
  end if;

  -- quién clasificó o confirmó la sucursal a mano por última vez (la foto del nombre al momento del cambio)
  select coalesce(nullif(btrim(b.usuario_nombre), ''), b.usuario_email), b.creado_el into v_quien, v_cuando
    from public.ticket_sucursal_bitacora b
   where b.ticket_id = v.id and b.tipo_cambio in ('cambio', 'confirmacion')
   order by b.creado_el desc, b.id desc
   limit 1;

  select * into d from public.ticket_calendario_decision(v.promovendedora_id, v.creado_el);

  return jsonb_build_object(
    'ok', true,
    'ticket', jsonb_build_object('id', v.id, 'promovendedoraId', v.promovendedora_id, 'sucursalId', v.sucursal_id, 'origen', v.sucursal_origen,
                                 'clasificadaPor', case when v.sucursal_origen = 'manual' then v_quien end,
                                 'clasificadaEl', case when v.sucursal_origen = 'manual' then coalesce(v.sucursal_clasificada_el, v_cuando) end),
    'calendario', jsonb_build_object(
      'aplica', d.aplica, 'caso', d.caso, 'fecha', d.fecha, 'hora', to_char(d.hora, 'HH24:MI'), 'sucursalId', d.sucursal_id,
      'visitas', coalesce((
        select jsonb_agg(jsonb_build_object('sucursalId', vi.sucursal_id, 'sucursal', s.nombre, 'desde', to_char(vi.hora_inicio, 'HH24:MI'), 'hasta', to_char(vi.hora_fin, 'HH24:MI')) order by vi.hora_inicio)
          from public.promovendedora_visitas vi join public.sucursales s on s.id = vi.sucursal_id
         where vi.promovendedora_id = v.promovendedora_id and vi.fecha = d.fecha
      ), '[]'::jsonb)),
    'asignadas', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena) order by s.cadena nulls last, s.nombre)
        from public.sucursales s
       where s.id in (select ps.sucursal_id from public.promovendedora_sucursal ps
                       where ps.promovendedora_id = v.promovendedora_id and coalesce(ps.estatus, 'activa') = 'activa')
    ), '[]'::jsonb),
    'otras', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'cadena', s.cadena) order by s.cadena nulls last, s.nombre)
        from public.sucursales s
       where s.id not in (select ps.sucursal_id from public.promovendedora_sucursal ps
                           where ps.promovendedora_id = v.promovendedora_id and coalesce(ps.estatus, 'activa') = 'activa')
    ), '[]'::jsonb)
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ticket_sucursales_opciones(p_ticket_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.ticket_sucursales_opciones(p_ticket_id bigint) to service_role;


set check_function_bodies = false;

-- public.tickets_trigger_calendario()
CREATE OR REPLACE FUNCTION public.tickets_trigger_calendario()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d       record;
  v_ant   text;
  v_nueva text;
begin
  if new.sucursal_origen = 'manual' then
    return new;            -- una decisión de una persona no se pisa
  end if;

  select * into d from public.ticket_calendario_decision(new.promovendedora_id, new.creado_el);
  if not d.aplica then
    return new;            -- una sola sucursal: queda la que puso el procesador, como siempre
  end if;

  new.sucursal_procesador_id := new.sucursal_id;     -- lo que asignó el procesador, por si hay que volver a ello
  if d.sucursal_id is null then
    new.sucursal_origen := 'procesador';             -- el calendario no puede decidir: se queda la del procesador
    return new;
  end if;

  select nombre into v_ant   from public.sucursales where id = new.sucursal_id;
  select nombre into v_nueva from public.sucursales where id = d.sucursal_id;
  insert into public.ticket_sucursal_bitacora (
    ticket_id, promovendedora_id, tipo_cambio,
    sucursal_anterior_id, sucursal_anterior_nombre, origen_anterior, sucursal_nueva_id, sucursal_nueva_nombre,
    usuario_nombre, usuario_rol, motivo
  ) values (
    new.id, new.promovendedora_id, 'calendario',
    new.sucursal_id, v_ant, new.sucursal_origen, d.sucursal_id, v_nueva,
    'Calendario de visitas', 'sistema', 'ticket_nuevo'
  );

  new.sucursal_id := d.sucursal_id;
  new.sucursal_origen := 'calendario';
  new.sucursal_clasificada_por := null;
  new.sucursal_clasificada_el := now();
  return new;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.tickets_trigger_calendario() from public, anon, authenticated, service_role;
grant execute on function public.tickets_trigger_calendario() to service_role;


set check_function_bodies = false;

-- public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a        record;
  t        record;
  v_r      jsonb;
  v_nombre text := nullif(btrim(coalesce(p_nombre, '')), '');
  v_todas  boolean := coalesce(p_todas, false);
  v_zonas  bigint[];
  v_rol    text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;

  -- solo una persona recién creada y todavía sin tocar (perfil automático con el rol de sistema)
  select * into t from public.perfiles where id = p_objetivo for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if t.origen <> 'automatico' or not exists (select 1 from public.roles where id = t.rol_id and es_sistema) then return jsonb_build_object('ok', false, 'error', 'no_es_nuevo'); end if;

  if v_nombre is not null and (char_length(v_nombre) < 2 or char_length(v_nombre) > 100) then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  v_zonas := coalesce((select array_agg(distinct z order by z) from unnest(coalesce(p_zonas, '{}'::bigint[])) z), '{}'::bigint[]);
  v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, p_rol_id, v_todas, v_zonas);
  if v_r is not null then return v_r; end if;
  if v_todas then v_zonas := '{}'::bigint[]; end if;

  update public.perfiles
     set nombre = coalesce(v_nombre, nombre), rol_id = p_rol_id, todas_las_zonas = v_todas, origen = 'panel',
         creado_por = p_actor, cambiar_password = true, activo = true, actualizado_el = now()
   where id = p_objetivo;
  insert into public.usuario_zonas (usuario_id, zona_id) select p_objetivo, unnest(v_zonas);
  select nombre into v_rol from public.roles where id = p_rol_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'usuario_creado', 'usuario', p_objetivo::text, coalesce(v_nombre, t.nombre, t.email),
          jsonb_build_object('email', t.email, 'rol', v_rol, 'todasLasZonas', v_todas, 'zonas', to_jsonb(v_zonas)));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.usuario_alta(p_actor uuid, p_objetivo uuid, p_nombre text, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;


set check_function_bodies = false;

-- public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a         record;
  t         record;
  v_r       jsonb;
  c         jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_nombre  text;
  v_rol     uuid;
  v_todas   boolean;
  v_zonas   bigint[];
  v_zonas_ant bigint[];
  v_activo  boolean;
  v_alcance boolean;
  v_rol_ant text;
  v_rol_nue text;
  v_accion  text;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;

  v_r := public._puede_tocar(p_actor, p_objetivo);
  if v_r is not null then return v_r; end if;
  select * into a from public._perfil_alcance(p_actor);
  select * into t from public.perfiles where id = p_objetivo for update;
  v_zonas_ant := coalesce((select array_agg(zona_id order by zona_id) from public.usuario_zonas where usuario_id = p_objetivo), '{}'::bigint[]);
  v_zonas := v_zonas_ant;

  v_nombre := t.nombre; v_rol := t.rol_id; v_todas := t.todas_las_zonas; v_activo := t.activo;

  if c ? 'nombre' then
    if jsonb_typeof(c -> 'nombre') <> 'string' then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
    v_nombre := btrim(c ->> 'nombre');
    if char_length(v_nombre) < 2 or char_length(v_nombre) > 100 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  end if;
  if c ? 'rol_id' then
    if jsonb_typeof(c -> 'rol_id') <> 'string' or (c ->> 'rol_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('ok', false, 'error', 'rol_invalido'); end if;
    v_rol := (c ->> 'rol_id')::uuid;
  end if;
  if c ? 'todas_las_zonas' then
    if jsonb_typeof(c -> 'todas_las_zonas') <> 'boolean' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
    v_todas := (c ->> 'todas_las_zonas')::boolean;
  end if;
  if c ? 'zonas' then
    if jsonb_typeof(c -> 'zonas') <> 'array' or exists (select 1 from jsonb_array_elements(c -> 'zonas') e where jsonb_typeof(e) <> 'number' or (e #>> '{}') !~ '^[0-9]+$') then
      return jsonb_build_object('ok', false, 'error', 'zona_invalida');
    end if;
    v_zonas := coalesce((select array_agg(distinct (e #>> '{}')::bigint order by (e #>> '{}')::bigint) from jsonb_array_elements(c -> 'zonas') e), '{}'::bigint[]);
  end if;
  if c ? 'activo' then
    if jsonb_typeof(c -> 'activo') <> 'boolean' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
    v_activo := (c ->> 'activo')::boolean;
  end if;
  if v_todas then v_zonas := '{}'::bigint[]; end if;

  v_alcance := v_rol is distinct from t.rol_id or v_todas is distinct from t.todas_las_zonas or v_zonas is distinct from v_zonas_ant;
  if v_alcance then
    v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, v_rol, v_todas, v_zonas);
    if v_r is not null then return v_r; end if;
  end if;

  if v_nombre is not distinct from t.nombre and not v_alcance and v_activo = t.activo then return jsonb_build_object('ok', true, 'sinCambios', true); end if;

  select nombre into v_rol_ant from public.roles where id = t.rol_id;
  select nombre into v_rol_nue from public.roles where id = v_rol;
  update public.perfiles set nombre = v_nombre, rol_id = v_rol, todas_las_zonas = v_todas, activo = v_activo, origen = 'panel', actualizado_el = now() where id = p_objetivo;
  if v_alcance then
    delete from public.usuario_zonas where usuario_id = p_objetivo;
    insert into public.usuario_zonas (usuario_id, zona_id) select p_objetivo, unnest(v_zonas);
  end if;
  v_accion := case when v_activo is distinct from t.activo and not v_activo then 'usuario_desactivado'
                   when v_activo is distinct from t.activo and v_activo then 'usuario_reactivado'
                   else 'usuario_editado' end;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, v_accion, 'usuario', p_objetivo::text, coalesce(v_nombre, t.email),
          jsonb_build_object(
            'email', t.email,
            'antes',   jsonb_build_object('nombre', t.nombre, 'rol', v_rol_ant, 'todasLasZonas', t.todas_las_zonas, 'zonas', to_jsonb(v_zonas_ant), 'activo', t.activo),
            'despues', jsonb_build_object('nombre', v_nombre, 'rol', v_rol_nue, 'todasLasZonas', v_todas, 'zonas', to_jsonb(v_zonas), 'activo', v_activo)));
  return jsonb_build_object('ok', true, 'sinCambios', false, 'activo', v_activo, 'accion', v_accion);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.usuario_editar(p_actor uuid, p_objetivo uuid, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a   record;
  t   record;
  v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  v_r := public._puede_tocar(p_actor, p_objetivo);
  if v_r is not null then return v_r; end if;
  select * into a from public._perfil_alcance(p_actor);
  select * into t from public._perfil_alcance(p_objetivo);
  update public.perfiles set cambiar_password = true, actualizado_el = now() where id = p_objetivo;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'password_restablecida', 'usuario', p_objetivo::text, t.nombre, jsonb_build_object('email', t.email));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public.usuario_password_restablecida(p_actor uuid, p_objetivo uuid) to service_role;


set check_function_bodies = false;

-- public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid)
CREATE OR REPLACE FUNCTION public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  v_r := public._puede_tocar(p_actor, p_objetivo);
  return coalesce(v_r, jsonb_build_object('ok', true));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid) from public, anon, authenticated, service_role;
grant execute on function public.usuario_puede_gestionar(p_actor uuid, p_objetivo uuid) to service_role;


set check_function_bodies = false;

-- public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
CREATE OR REPLACE FUNCTION public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a   record;
  v_r jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('accesos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('usuarios.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  v_r := public._validar_asignacion(a.permisos, a.todas, a.zonas, p_rol_id, coalesce(p_todas, false), p_zonas);
  return coalesce(v_r, jsonb_build_object('ok', true));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) from public, anon, authenticated, service_role;
grant execute on function public.usuario_validar_asignacion(p_actor uuid, p_rol_id uuid, p_todas boolean, p_zonas bigint[]) to service_role;


set check_function_bodies = false;

-- public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean)
CREATE OR REPLACE FUNCTION public.ventas_listar(p_actor uuid, p_filtros jsonb DEFAULT '{}'::jsonb, p_orden text DEFAULT 'fecha'::text, p_dir text DEFAULT 'desc'::text, p_desde integer DEFAULT 0, p_limite integer DEFAULT 25, p_resumen boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; v_col text; v_dir text;
  v_zona text; v_suc text; v_clas text; v_q text; v_fdesde date; v_fhasta date; v_patron text;
  v_filtrado text; v_resumen jsonb; v_filas jsonb; v_col_p text;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('ventas.ver' = any (a.permisos)) or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;

  v_col := case p_orden when 'fecha' then 'f.creado_el' when 'zona' then 'f.zona' when 'vendedor' then 'f.vendedor' when 'piezas' then 'f.piezas' when 'total' then 'f.monto_total' end;
  v_dir := lower(coalesce(p_dir, ''));
  v_col_p := replace(v_col, 'f.', 'p.');
  if v_col is null or v_dir not in ('asc', 'desc') or p_desde is null or p_desde < 0 or p_limite is null or p_limite < 1 or p_limite > 500 then
    return jsonb_build_object('ok', false, 'error', 'parametros_invalidos');
  end if;

  begin
    v_zona := nullif(p_filtros ->> 'zona', '');
    v_suc  := nullif(p_filtros ->> 'sucursal', '');
    v_clas := nullif(p_filtros ->> 'clasificacion', '');
    v_q    := nullif(btrim(left(coalesce(p_filtros ->> 'q', ''), 100)), '');
    v_fdesde := nullif(p_filtros ->> 'desde', '')::date;
    v_fhasta := nullif(p_filtros ->> 'hasta', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'error', 'filtros_invalidos');
  end;
  if v_clas is not null and v_clas not in ('sin_clasificar', 'con_externos', 'manual') then
    return jsonb_build_object('ok', false, 'error', 'filtros_invalidos');
  end if;
  -- la búsqueda es un texto, no un patrón: los comodines de LIKE se escapan
  v_patron := case when v_q is null then null else '%' || replace(replace(replace(lower(v_q), '\', '\\'), '%', '\%'), '_', '\_') || '%' end;

  -- Los filtros se escriben una sola vez. El encabezado (total y resumen) y la página son dos consultas distintas: así, al cambiar de página, la base solo recorre las filas
  -- que necesita (con el índice de fecha) en lugar de calcular todo el historial filtrado.
  v_filtrado := $q$(
      select f.* from public._ventas_base($1, $2) f
       where ($3::text is null or f.zona = $3)
         and ($4::text is null or f.sucursales = $4)
         and ($5::date is null or (f.creado_el at time zone 'America/Mexico_City')::date >= $5)
         and ($6::date is null or (f.creado_el at time zone 'America/Mexico_City')::date <= $6)
         and ($7::text is null or case $7
               when 'sin_clasificar' then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and (i.marca_tipo is null or i.marca_tipo = ''))
               when 'con_externos'   then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and i.marca_tipo is not null and i.marca_tipo <> '' and lower(btrim(i.marca_tipo)) <> 'seasons')
               when 'manual'         then exists (select 1 from public.ticket_item i where i.ticket_id = f.id and i.clasificacion_manual)
             end)
         and ($8::text is null or lower(concat_ws(' ', f.id::text, f.vendedor, f.zona, f.sucursales, f.cliente, f.meses_sin_intereses,
               to_char(f.creado_el at time zone 'America/Mexico_City', 'DD/MM/YY'), f.monto_total::text, f.piezas::text)) like $8 escape '\')
    )$q$;

  if coalesce(p_resumen, true) then
    execute format($q$
      select jsonb_build_object(
        'total', count(*), 'piezas', coalesce(sum(piezas), 0),
        'conValor', count(*) filter (where monto_total > 0), 'sumaConValor', coalesce(sum(monto_total) filter (where monto_total > 0), 0),
        'promovendedoras', count(distinct vendedor) filter (where vendedor <> 'Desconocido'),
        'sucursales', count(distinct sucursales) filter (where sucursales <> 'Sin sucursal asignada'),
        'conCliente', count(*) filter (where c_nombre is not null and c_nombre <> ''),
        'conFoto', count(*) filter (where coalesce(url_imagen, '') <> ''))
      from %1$s f $q$, v_filtrado)
    into v_resumen using a.todas, a.zonas, v_zona, v_suc, v_fdesde, v_fhasta, v_clas, v_patron;
  end if;

  execute format($q$
    select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'monto_total', p.monto_total, 'url_imagen', p.url_imagen, 'creado_el', p.creado_el, 'meses_sin_intereses', p.meses_sin_intereses, 'promovendedora_id', p.promovendedora_id,
        'ticket_item', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'nombre', i.nombre, 'sku', i.sku, 'cantidad', i.cantidad, 'precio_unitario', i.precio_unitario,
            'precio_total', i.precio_total, 'marca_tipo', i.marca_tipo, 'descuento_liverpool', i.descuento_liverpool, 'precio_sin_descuento', i.precio_sin_descuento,
            'clasificado', i.clasificado, 'clasificacion_manual', i.clasificacion_manual) order by i.id) from public.ticket_item i where i.ticket_id = p.id), '[]'::jsonb),
        'clientes', case when p.c_id is null then null else jsonb_build_object('nombre', p.c_nombre) end,
        'sucursal_1', case when p.s1_id is null then null else jsonb_build_object('id', p.s1_id, 'nombre', p.s1_nombre, 'zonas', case when p.z1_id is null then null else jsonb_build_object('id', p.z1_id, 'nombre', p.z1_nombre) end) end,
        'sucursal_2', case when p.s2_id is null then null else jsonb_build_object('id', p.s2_id, 'nombre', p.s2_nombre) end,
        'promovendedoras', case when p.p_id is null then null else jsonb_build_object('nombre', p.p_nombre, 'zonas', case when p.zp_id is null then null else jsonb_build_object('id', p.zp_id, 'nombre', p.zp_nombre) end) end
      ) order by %3$s %2$s, p.id desc), '[]'::jsonb)
    from (select f.* from %4$s f order by %1$s %2$s, f.id desc offset $9 limit $10) p $q$, v_col, v_dir, v_col_p, v_filtrado)
  into v_filas using a.todas, a.zonas, v_zona, v_suc, v_fdesde, v_fhasta, v_clas, v_patron, p_desde, p_limite;

  return jsonb_build_object('ok', true, 'total', (v_resumen ->> 'total')::bigint, 'resumen', v_resumen, 'filas', v_filas);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean) from public, anon, authenticated, service_role;
grant execute on function public.ventas_listar(p_actor uuid, p_filtros jsonb, p_orden text, p_dir text, p_desde integer, p_limite integer, p_resumen boolean) to service_role;


set check_function_bodies = false;

-- public.ventas_opciones(p_actor uuid)
CREATE OR REPLACE FUNCTION public.ventas_opciones(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a record;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('ventas.ver' = any (a.permisos)) or (not a.todas and coalesce(array_length(a.zonas, 1), 0) = 0) then
    return jsonb_build_object('ok', false, 'error', 'sin_permiso');
  end if;
  return (
    with b as (select distinct f.zona, f.sucursales from public._ventas_base(a.todas, a.zonas) f)
    select jsonb_build_object('ok', true,
      'zonas', coalesce((select jsonb_agg(z order by z) from (select distinct zona as z from b where zona <> 'Sin zona') q), '[]'::jsonb),
      'sucursales', coalesce((select jsonb_agg(s order by s) from (select distinct sucursales as s from b where sucursales <> 'Sin sucursal asignada') q), '[]'::jsonb))
  );
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.ventas_opciones(p_actor uuid) from public, anon, authenticated, service_role;
grant execute on function public.ventas_opciones(p_actor uuid) to service_role;


set check_function_bodies = false;

-- public.visita_crear(p_actor uuid, p_promovendedora text, p_sucursal bigint, p_fechas date[], p_inicio time without time zone, p_fin time without time zone, p_nota text)
CREATE OR REPLACE FUNCTION public.visita_crear(p_actor uuid, p_promovendedora text, p_sucursal bigint, p_fechas date[], p_inicio time without time zone, p_fin time without time zone, p_nota text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  p      record;
  v_f    date[];
  v_nota text := nullif(btrim(coalesce(p_nota, '')), '');
  v_sn   text;
  v_conf date[];
begin
  perform pg_advisory_xact_lock(hashtext('visitas'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.visitas' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into p from public.promovendedoras where id = p_promovendedora;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  select s.nombre into v_sn from public.sucursales s
   where s.id = p_sucursal and exists (select 1 from public.promovendedora_sucursal ps where ps.promovendedora_id = p.id and ps.sucursal_id = s.id and ps.estatus = 'activa');
  if p_sucursal is null or v_sn is null then return jsonb_build_object('ok', false, 'error', 'sucursal_no_asignada'); end if;

  select coalesce(array_agg(distinct x order by x), '{}') into v_f from unnest(coalesce(p_fechas, '{}')) x where x is not null;
  if cardinality(v_f) < 1 or cardinality(v_f) > 62 then return jsonb_build_object('ok', false, 'error', 'fecha_invalida'); end if;
  if v_f[1] < current_date - 400 or v_f[cardinality(v_f)] > current_date + 400 then return jsonb_build_object('ok', false, 'error', 'fecha_invalida'); end if;
  if p_inicio is null or p_fin is null or p_fin <= p_inicio then return jsonb_build_object('ok', false, 'error', 'horario_invalido'); end if;
  if v_nota is not null and char_length(v_nota) > 200 then return jsonb_build_object('ok', false, 'error', 'nota_invalida'); end if;

  select coalesce(array_agg(distinct v.fecha order by v.fecha), '{}') into v_conf
    from public.promovendedora_visitas v
   where v.promovendedora_id = p.id and v.fecha = any (v_f) and v.hora_inicio < p_fin and v.hora_fin > p_inicio;
  if cardinality(v_conf) > 0 then
    return jsonb_build_object('ok', false, 'error', 'visita_traslapada', 'detalle', jsonb_build_object('fechas', to_jsonb(v_conf[1:10]), 'total', cardinality(v_conf)));
  end if;

  insert into public.promovendedora_visitas (promovendedora_id, sucursal_id, fecha, hora_inicio, hora_fin, nota, creado_por)
  select p.id, p_sucursal, f, p_inicio, p_fin, v_nota, p_actor from unnest(v_f) f;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'visitas_programadas', 'promovendedora', p.id, p.nombre,
          jsonb_build_object('sucursal', v_sn, 'dias', cardinality(v_f), 'primera', v_f[1], 'ultima', v_f[cardinality(v_f)], 'horario', left(p_inicio::text, 5) || '–' || left(p_fin::text, 5)));
  return jsonb_build_object('ok', true, 'creadas', cardinality(v_f));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visita_crear(p_actor uuid, p_promovendedora text, p_sucursal bigint, p_fechas date[], p_inicio time without time zone, p_fin time without time zone, p_nota text) from public, anon, authenticated, service_role;
grant execute on function public.visita_crear(p_actor uuid, p_promovendedora text, p_sucursal bigint, p_fechas date[], p_inicio time without time zone, p_fin time without time zone, p_nota text) to service_role;


set check_function_bodies = false;

-- public.visita_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
CREATE OR REPLACE FUNCTION public.visita_editar(p_actor uuid, p_id bigint, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  t      record;
  p      record;
  c      jsonb := coalesce(p_cambios, '{}'::jsonb);
  v_suc  bigint; v_fecha date; v_ini time; v_fin time; v_nota text;
  v_sn_a text; v_sn_n text;
begin
  perform pg_advisory_xact_lock(hashtext('visitas'));
  if jsonb_typeof(c) <> 'object' then return jsonb_build_object('ok', false, 'error', 'cambios_invalidos'); end if;
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.visitas' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public.promovendedora_visitas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  select * into p from public.promovendedoras where id = t.promovendedora_id;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;

  v_suc := t.sucursal_id; v_fecha := t.fecha; v_ini := t.hora_inicio; v_fin := t.hora_fin; v_nota := t.nota;
  if c ? 'sucursal_id' then
    if jsonb_typeof(c -> 'sucursal_id') <> 'number' or (c ->> 'sucursal_id') !~ '^[0-9]+$' then return jsonb_build_object('ok', false, 'error', 'sucursal_no_asignada'); end if;
    v_suc := (c ->> 'sucursal_id')::bigint;
    if v_suc <> t.sucursal_id and not exists (select 1 from public.promovendedora_sucursal ps where ps.promovendedora_id = p.id and ps.sucursal_id = v_suc and ps.estatus = 'activa') then
      return jsonb_build_object('ok', false, 'error', 'sucursal_no_asignada');
    end if;
  end if;
  if c ? 'fecha' then
    v_fecha := case when jsonb_typeof(c -> 'fecha') = 'string' then public._vis_fecha(c ->> 'fecha') end;
    if v_fecha is null or v_fecha < current_date - 400 or v_fecha > current_date + 400 then return jsonb_build_object('ok', false, 'error', 'fecha_invalida'); end if;
  end if;
  if c ? 'hora_inicio' then
    v_ini := case when jsonb_typeof(c -> 'hora_inicio') = 'string' then public._vis_hora(c ->> 'hora_inicio') end;
    if v_ini is null then return jsonb_build_object('ok', false, 'error', 'horario_invalido'); end if;
  end if;
  if c ? 'hora_fin' then
    v_fin := case when jsonb_typeof(c -> 'hora_fin') = 'string' then public._vis_hora(c ->> 'hora_fin') end;
    if v_fin is null then return jsonb_build_object('ok', false, 'error', 'horario_invalido'); end if;
  end if;
  if v_fin <= v_ini then return jsonb_build_object('ok', false, 'error', 'horario_invalido'); end if;
  if c ? 'nota' then
    if coalesce(jsonb_typeof(c -> 'nota'), 'null') not in ('string', 'null') then return jsonb_build_object('ok', false, 'error', 'nota_invalida'); end if;
    v_nota := nullif(btrim(coalesce(c ->> 'nota', '')), '');
    if v_nota is not null and char_length(v_nota) > 200 then return jsonb_build_object('ok', false, 'error', 'nota_invalida'); end if;
  end if;

  if v_suc = t.sucursal_id and v_fecha = t.fecha and v_ini = t.hora_inicio and v_fin = t.hora_fin and v_nota is not distinct from t.nota then
    return jsonb_build_object('ok', true, 'sinCambios', true);
  end if;
  if exists (select 1 from public.promovendedora_visitas v where v.promovendedora_id = p.id and v.id <> p_id and v.fecha = v_fecha and v.hora_inicio < v_fin and v.hora_fin > v_ini) then
    return jsonb_build_object('ok', false, 'error', 'visita_traslapada', 'detalle', jsonb_build_object('fechas', jsonb_build_array(v_fecha), 'total', 1));
  end if;

  update public.promovendedora_visitas set sucursal_id = v_suc, fecha = v_fecha, hora_inicio = v_ini, hora_fin = v_fin, nota = v_nota, actualizado_el = now() where id = p_id;
  select nombre into v_sn_a from public.sucursales where id = t.sucursal_id;  select nombre into v_sn_n from public.sucursales where id = v_suc;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'visita_editada', 'promovendedora', p.id, p.nombre,
          jsonb_build_object('antes',   jsonb_build_object('sucursal', v_sn_a, 'fecha', t.fecha, 'horario', left(t.hora_inicio::text, 5) || '–' || left(t.hora_fin::text, 5), 'nota', t.nota),
                             'despues', jsonb_build_object('sucursal', v_sn_n, 'fecha', v_fecha, 'horario', left(v_ini::text, 5) || '–' || left(v_fin::text, 5), 'nota', v_nota)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visita_editar(p_actor uuid, p_id bigint, p_cambios jsonb) from public, anon, authenticated, service_role;
grant execute on function public.visita_editar(p_actor uuid, p_id bigint, p_cambios jsonb) to service_role;


set check_function_bodies = false;

-- public.visita_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.visita_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; t record; p record; v_sn text;
begin
  perform pg_advisory_xact_lock(hashtext('visitas'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.visitas' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into t from public.promovendedora_visitas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  select * into p from public.promovendedoras where id = t.promovendedora_id;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select nombre into v_sn from public.sucursales where id = t.sucursal_id;
  delete from public.promovendedora_visitas where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'visita_eliminada', 'promovendedora', p.id, p.nombre,
          jsonb_build_object('antes', jsonb_build_object('sucursal', v_sn, 'fecha', t.fecha, 'horario', left(t.hora_inicio::text, 5) || '–' || left(t.hora_fin::text, 5), 'nota', t.nota)));
  return jsonb_build_object('ok', true);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visita_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.visita_eliminar(p_actor uuid, p_id bigint) to service_role;


set check_function_bodies = false;

-- public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date)
CREATE OR REPLACE FUNCTION public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record; p record; v_v jsonb;
begin
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('promovendedoras.ver' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  select * into p from public.promovendedoras where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if not a.todas and (p.zona_id is null or not (p.zona_id = any (a.zonas))) then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 400 then return jsonb_build_object('ok', false, 'error', 'rango_invalido'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'sucursalId', v.sucursal_id, 'sucursal', s.nombre, 'fecha', v.fecha, 'horaInicio', left(v.hora_inicio::text, 5), 'horaFin', left(v.hora_fin::text, 5), 'nota', v.nota) order by v.fecha, v.hora_inicio), '[]'::jsonb) into v_v
    from public.promovendedora_visitas v join public.sucursales s on s.id = v.sucursal_id
   where v.promovendedora_id = p_id and v.fecha between p_desde and p_hasta;
  return jsonb_build_object('ok', true, 'visitas', v_v);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date) from public, anon, authenticated, service_role;
grant execute on function public.visitas_listar(p_actor uuid, p_id text, p_desde date, p_hasta date) to service_role;


set check_function_bodies = false;

-- public.visitas_trigger_reevaluar()
CREATE OR REPLACE FUNCTION public.visitas_trigger_reevaluar()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' then
    perform public.ticket_reevaluar_calendario(new.promovendedora_id, new.fecha);
  elsif tg_op = 'DELETE' then
    perform public.ticket_reevaluar_calendario(old.promovendedora_id, old.fecha);
  else
    perform public.ticket_reevaluar_calendario(old.promovendedora_id, old.fecha);
    if new.promovendedora_id is distinct from old.promovendedora_id or new.fecha is distinct from old.fecha then
      perform public.ticket_reevaluar_calendario(new.promovendedora_id, new.fecha);
    end if;
  end if;
  return null;
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.visitas_trigger_reevaluar() from public, anon, authenticated, service_role;
grant execute on function public.visitas_trigger_reevaluar() to service_role;


set check_function_bodies = false;

-- public.zona_crear(p_actor uuid, p_nombre text)
CREATE OR REPLACE FUNCTION public.zona_crear(p_actor uuid, p_nombre text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  v_nom  text := regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g');
  v_dup  record;
  v_id   bigint;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  if char_length(v_nom) < 2 or char_length(v_nom) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  select id, nombre into v_dup from public.zonas where _cat_clave(nombre) = _cat_clave(v_nom) limit 1;
  if found then return jsonb_build_object('ok', false, 'error', 'nombre_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;

  insert into public.zonas (nombre) values (v_nom) returning id into v_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'zona_creada', 'zona', v_id::text, v_nom, jsonb_build_object('nombre', v_nom));
  return jsonb_build_object('ok', true, 'id', v_id);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.zona_crear(p_actor uuid, p_nombre text) from public, anon, authenticated, service_role;
grant execute on function public.zona_crear(p_actor uuid, p_nombre text) to service_role;


set check_function_bodies = false;

-- public.zona_editar(p_actor uuid, p_id bigint, p_nombre text)
CREATE OR REPLACE FUNCTION public.zona_editar(p_actor uuid, p_id bigint, p_nombre text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a      record;
  t      record;
  v_nom  text := regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g');
  v_dup  record;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.zonas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;
  if char_length(v_nom) < 2 or char_length(v_nom) > 60 then return jsonb_build_object('ok', false, 'error', 'nombre_invalido'); end if;
  if v_nom = t.nombre then return jsonb_build_object('ok', true, 'sinCambios', true); end if;
  select id, nombre into v_dup from public.zonas where _cat_clave(nombre) = _cat_clave(v_nom) and id <> p_id limit 1;
  if found then return jsonb_build_object('ok', false, 'error', 'nombre_repetido', 'detalle', jsonb_build_object('nombre', v_dup.nombre)); end if;

  update public.zonas set nombre = v_nom, actualizado_el = now() where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'zona_editada', 'zona', p_id::text, v_nom, jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre), 'despues', jsonb_build_object('nombre', v_nom)));
  return jsonb_build_object('ok', true, 'sinCambios', false);
exception
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'nombre_repetido');
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.zona_editar(p_actor uuid, p_id bigint, p_nombre text) from public, anon, authenticated, service_role;
grant execute on function public.zona_editar(p_actor uuid, p_id bigint, p_nombre text) to service_role;


set check_function_bodies = false;

-- public.zona_eliminar(p_actor uuid, p_id bigint)
CREATE OR REPLACE FUNCTION public.zona_eliminar(p_actor uuid, p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a    record;
  t    record;
  n_s  bigint; n_p bigint; n_v bigint; n_u bigint;
begin
  perform pg_advisory_xact_lock(hashtext('catalogos'));
  select * into a from public._perfil_alcance(p_actor);
  if not found or not a.activo or not ('catalogos.gestionar' = any (a.permisos)) then return jsonb_build_object('ok', false, 'error', 'sin_permiso'); end if;
  if not a.todas then return jsonb_build_object('ok', false, 'error', 'sin_poder_zona'); end if;
  select * into t from public.zonas where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_encontrado'); end if;

  select count(*) into n_s from public.sucursales where zona_id = p_id;
  select count(*) into n_p from public.promovendedoras where zona_id = p_id;
  select count(*) into n_v from public.supervisoras where zona_id = p_id;
  select count(*) into n_u from public.usuario_zonas where zona_id = p_id;
  if n_s + n_p + n_v + n_u > 0 then
    return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre, 'sucursales', n_s, 'promovendedoras', n_p, 'supervisoras', n_v, 'usuarios', n_u));
  end if;

  delete from public.zonas where id = p_id;
  insert into public.bitacora_accesos (actor_id, actor_nombre, actor_email, accion, objetivo_tipo, objetivo_id, objetivo_nombre, detalle)
  values (p_actor, a.nombre, a.email, 'zona_eliminada', 'zona', p_id::text, t.nombre, jsonb_build_object('antes', jsonb_build_object('nombre', t.nombre)));
  return jsonb_build_object('ok', true);
exception
  when foreign_key_violation then return jsonb_build_object('ok', false, 'error', 'en_uso', 'detalle', jsonb_build_object('nombre', t.nombre));
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.zona_eliminar(p_actor uuid, p_id bigint) from public, anon, authenticated, service_role;
grant execute on function public.zona_eliminar(p_actor uuid, p_id bigint) to service_role;
