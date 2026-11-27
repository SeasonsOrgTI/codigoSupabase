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
