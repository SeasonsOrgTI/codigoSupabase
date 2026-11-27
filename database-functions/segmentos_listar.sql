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
