import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

serve(async () => {
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const supabase = createClient(supabaseUrl, serviceKey);

  console.log("=== INICIANDO ORQUESTADOR ===");

  const { data: telefonos, error } = await supabase.rpc('obtener_telefonos_listos');

  if (error) {
    console.error("Error ejecutando RPC obtener_telefonos_listos:", error);
    return new Response(JSON.stringify({ error: error.message }), { status: 500 });
  }

  if (!telefonos || telefonos.length === 0) {
    console.log("Resultado: Sin lotes pendientes.");
    return new Response(JSON.stringify({ status: "Sin lotes pendientes" }), { status: 200 });
  }

  console.log(`Lotes listos detectados (${telefonos.length}):`, telefonos);

  // AJUSTE: Asegúrate de que este nombre sea EXACTAMENTE el de tu Edge Function desplegada
  // Si en Supabase tu worker se llama "procesador-tickets", cambia este valor a "procesador-tickets"
  const NOMBRE_WORKER = "procesador-tickets";

  const invocaciones = telefonos.map(async (row: { telefono_promovendedora: string }) => {
    const endpointWorker = `${supabaseUrl}/functions/v1/${NOMBRE_WORKER}`;
    console.log(`Invocando worker para ${row.telefono_promovendedora} -> ${endpointWorker}`);

    try {
      const res = await fetch(endpointWorker, {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${serviceKey}`,
          'Content-Type': 'application/json'
        },
        body: JSON.stringify({ telefono: row.telefono_promovendedora })
      });

      const respuestaTexto = await res.text();
      console.log(`Respuesta del Worker [HTTP ${res.status}] para ${row.telefono_promovendedora}:`, respuestaTexto);
    } catch (err) {
      console.error(`Error de red invocando a ${row.telefono_promovendedora}:`, err);
    }
  });

  await Promise.all(invocaciones);

  return new Response(JSON.stringify({ status: "Workers disparados", total: telefonos.length }), { status: 200 });
});