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
