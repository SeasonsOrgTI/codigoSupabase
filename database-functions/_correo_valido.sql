set check_function_bodies = false;

-- public._correo_valido(c text)
CREATE OR REPLACE FUNCTION public._correo_valido(c text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select nullif(btrim(c), '') is not null
     and char_length(btrim(c)) <= 254
     and btrim(c) !~ '\s'
     and btrim(c) ~* '^[A-Za-z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*\.[A-Za-z]{2,}$'
     and btrim(c) !~ '\.\.'
     and btrim(c) !~ '^\.'
     and split_part(btrim(c), '@', 1) !~ '\.$';
$function$
;

-- Permisos de ejecución que tiene hoy: primero se quitan los que trae por omisión una función nueva y luego se conceden los actuales
revoke all on function public._correo_valido(c text) from public, anon, authenticated, service_role;
grant execute on function public._correo_valido(c text) to service_role;
