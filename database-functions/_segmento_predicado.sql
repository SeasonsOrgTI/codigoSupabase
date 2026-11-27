set check_function_bodies = false;

-- public._segmento_predicado(p_reglas jsonb, p_modo text)
CREATE OR REPLACE FUNCTION public._segmento_predicado(p_reglas jsonb, p_modo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  hoy constant text := '(timezone(''America/Mexico_City'', now()))::date';
  n integer; i integer; r jsonb; campo text; op text; v jsonb; piezas text[] := '{}'; p text; col text;
  ids bigint[]; txt text[]; x numeric; y numeric; d1 date; d2 date; dias integer;
begin
  if p_modo is null or p_modo not in ('todas', 'alguna') then return jsonb_build_object('ok', false, 'error', 'modo_invalido'); end if;
  if p_reglas is null or jsonb_typeof(p_reglas) <> 'array' then return jsonb_build_object('ok', false, 'error', 'reglas_invalidas'); end if;
  n := jsonb_array_length(p_reglas);
  if n > 15 then return jsonb_build_object('ok', false, 'error', 'demasiadas_reglas'); end if;

  for i in 0 .. n - 1 loop
    r := p_reglas -> i; p := null;
    if jsonb_typeof(r) <> 'object' then return jsonb_build_object('ok', false, 'error', 'regla_invalida', 'indice', i); end if;
    campo := r ->> 'campo'; op := r ->> 'op'; v := r -> 'valor';

    if campo in ('zona', 'sucursal') then
      if op in ('en', 'no_en') and public._seg_ids_ok(v) then
        ids := array(select (e #>> '{}')::bigint from jsonb_array_elements(v) e);
        if campo = 'zona' then
          p := case op when 'en' then format('b.zona_id = any (%L::bigint[])', ids) else format('(b.zona_id is null or b.zona_id <> all (%L::bigint[]))', ids) end;
        else
          p := case op when 'en' then format('b.sucursal_ids && %L::bigint[]', ids) else format('not (b.sucursal_ids && %L::bigint[])', ids) end;
        end if;
      end if;

    elsif campo in ('cadena', 'colonia', 'codigo_postal') then
      if op in ('en', 'no_en') and public._seg_textos_ok(v) then
        txt := array(select lower(btrim(e #>> '{}')) from jsonb_array_elements(v) e);
        if campo = 'cadena' then
          p := case op when 'en' then format('b.cadenas_n && %L::text[]', txt) else format('not (b.cadenas_n && %L::text[])', txt) end;
        elsif campo = 'colonia' then
          p := case op when 'en' then format('b.colonia_n = any (%L::text[])', txt) else format('(b.colonia_n is null or b.colonia_n <> all (%L::text[]))', txt) end;
        else
          p := case op when 'en' then format('lower(btrim(b.codigo_postal)) = any (%L::text[])', txt)
                       else format('(nullif(btrim(b.codigo_postal), '''') is null or lower(btrim(b.codigo_postal)) <> all (%L::text[]))', txt) end;
        end if;
      end if;

    elsif campo in ('registro', 'ultima_compra', 'primera_compra') then
      col := case campo when 'registro' then 'b.registro_dia' when 'ultima_compra' then 'b.ultima' else 'b.primera' end;
      if op in ('en_ultimos_dias', 'hace_mas_de_dias') then
        if jsonb_typeof(v) = 'number' and (v #>> '{}') ~ '^[0-9]{1,4}$' then
          dias := (v #>> '{}')::integer;
          if dias <= 3650 then p := case op when 'en_ultimos_dias' then format('%s >= %s - %s', col, hoy, dias) else format('%s < %s - %s', col, hoy, dias) end; end if;
        end if;
      elsif op = 'entre' then
        if jsonb_typeof(v) = 'array' and jsonb_array_length(v) = 2 and jsonb_typeof(v -> 0) = 'string' and jsonb_typeof(v -> 1) = 'string' then
          d1 := public._cat_fecha(v ->> 0); d2 := public._cat_fecha(v ->> 1);
          if d1 is not null and d2 is not null and d1 <= d2 then p := format('%s between %L::date and %L::date', col, d1, d2); end if;
        end if;
      end if;

    elsif campo in ('compras', 'total_gastado', 'ticket_promedio') then
      col := case campo when 'compras' then 'b.compras' when 'total_gastado' then 'b.monto' else 'b.ticket_promedio' end;
      if op in ('>=', '<=', '=') then
        if jsonb_typeof(v) = 'number' then
          x := (v #>> '{}')::numeric;
          if x between 0 and 1000000000 then p := format('%s %s %L::numeric', col, op, x); end if;
        end if;
      elsif op = 'entre' then
        if jsonb_typeof(v) = 'array' and jsonb_array_length(v) = 2 and jsonb_typeof(v -> 0) = 'number' and jsonb_typeof(v -> 1) = 'number' then
          x := (v ->> 0)::numeric; y := (v ->> 1)::numeric;
          if x >= 0 and y >= x and y <= 1000000000 then p := format('%s between %L::numeric and %L::numeric', col, x, y); end if;
        end if;
      end if;

    elsif campo = 'marca' then
      if op = 'es' and jsonb_typeof(v) = 'string' then
        p := case v #>> '{}' when 'compra_seasons' then 'b.n_seasons > 0' when 'solo_seasons' then '(b.n_seasons > 0 and b.n_externos = 0)'
                              when 'solo_externas' then '(b.n_externos > 0 and b.n_seasons = 0)' when 'mixta' then '(b.n_seasons > 0 and b.n_externos > 0)' else null end;
      end if;

    elsif campo in ('msi', 'descuento') then
      if op in ('si', 'no') then p := case when op = 'si' then '' else 'not ' end || case campo when 'msi' then 'b.con_msi' else 'b.con_desc' end; end if;

    elsif campo in ('correo', 'telefono') then
      if op in ('tiene', 'no_tiene') then p := case when op = 'tiene' then '' else 'not ' end || case campo when 'correo' then 'b.correo_valido' else 'b.tiene_tel' end; end if;
    end if;

    if p is null then return jsonb_build_object('ok', false, 'error', 'regla_invalida', 'indice', i, 'campo', campo); end if;
    piezas := piezas || ('(' || p || ')');
  end loop;

  return jsonb_build_object('ok', true, 'sql', case when n = 0 then 'true' else array_to_string(piezas, case p_modo when 'todas' then ' and ' else ' or ' end) end);
end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._segmento_predicado(p_reglas jsonb, p_modo text) from public, anon, authenticated, service_role;
grant execute on function public._segmento_predicado(p_reglas jsonb, p_modo text) to service_role;
