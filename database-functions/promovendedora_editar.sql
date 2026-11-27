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
