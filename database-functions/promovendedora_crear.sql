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
