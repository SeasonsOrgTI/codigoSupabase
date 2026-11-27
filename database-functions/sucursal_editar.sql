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
