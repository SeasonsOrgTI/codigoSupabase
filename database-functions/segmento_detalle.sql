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
