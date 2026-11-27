set check_function_bodies = false;

-- public.nombres_equivalentes(a text, b text)
CREATE OR REPLACE FUNCTION public.nombres_equivalentes(a text, b text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when btrim(coalesce(a, '')) = '' or btrim(coalesce(b, '')) = '' then false
    else lower(btrim(a)) = lower(btrim(b))
      or (
        length(btrim(a)) >= 8 and length(btrim(b)) >= 8
        and (
          left(lower(btrim(a)), length(btrim(b))) = lower(btrim(b))
          or left(lower(btrim(b)), length(btrim(a))) = lower(btrim(a))
        )
      )
  end;
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public.nombres_equivalentes(a text, b text) from public, anon, authenticated, service_role;
grant execute on function public.nombres_equivalentes(a text, b text) to public;
grant execute on function public.nombres_equivalentes(a text, b text) to anon;
grant execute on function public.nombres_equivalentes(a text, b text) to authenticated;
grant execute on function public.nombres_equivalentes(a text, b text) to service_role;
