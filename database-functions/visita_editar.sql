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
