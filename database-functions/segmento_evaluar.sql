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
