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
