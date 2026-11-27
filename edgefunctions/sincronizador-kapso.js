import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

serve(async (req) => {
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const kapsoApiKey = Deno.env.get('KAPSO_API_KEY') ?? '';
  
  if (!kapsoApiKey) return new Response("Falta KAPSO_API_KEY", { status: 500 });

  const supabase = createClient(supabaseUrl, supabaseKey);
    
  let url = new URL("https://api.kapso.ai/platform/v1/whatsapp/messages");
  url.searchParams.set("limit", "100");

  // Límite de tiempo: Solo procesar mensajes de los últimos 7 días
  const SEVEN_DAYS_AGO = Math.floor(Date.now() / 1000) - (7 * 24 * 60 * 60);

  try {
    let totalImported = 0;
    let hasNextPage = true;
    let afterCursor = null;
    let loops = 0;
    const MAX_LOOPS = 30; // Tope de seguridad: 3,000 mensajes por ejecución

    while (hasNextPage && loops < MAX_LOOPS) {
      loops++;
      if (afterCursor) {
        url.searchParams.set("after", afterCursor);
      }

      const response = await fetch(url.toString(), {
        headers: {
          "X-API-Key": kapsoApiKey,
          "Accept": "application/json",
        },
      });

      if (!response.ok) {
        const errorText = await response.text();
        throw new Error(`Kapso API Error (${response.status}): ${errorText}`);
      }

      const page = await response.json();
      const messages = page.data ?? [];

      if (messages.length === 0) break;

      // Filtrar mensajes más viejos que 7 días
      const validMessages = messages.filter((msg: any) => parseInt(msg.timestamp, 10) >= SEVEN_DAYS_AGO);

      if (validMessages.length > 0) {
        const payload = validMessages.map((msg: any) => ({
          wamid: msg.id,
          timestamp: parseInt(msg.timestamp, 10),
          tipo: msg.type,
          sender: msg.from,
          receiver: msg.to,
          direccion: msg.kapso?.direction,
          estatus: msg.kapso?.status,
          contenido: msg.text?.body || msg.kapso?.content || null,
          tiene_media: !!(msg.image || msg.document || msg.audio || msg.video),
          raw_message: msg,
          
          // --- COLUMNAS NUEVAS EXTRAÍDAS ---
          contact_name: msg.kapso?.contact_name || null,
          conversation_id: msg.kapso?.whatsapp_conversation_id || null,
          phone_number_id: msg.kapso?.phone_number_id || null,
          media_url: msg.kapso?.media_url || null,
          caption_limpio: msg.image?.caption || msg.document?.caption || msg.video?.caption || null
        }));

        // Upsert en la base de datos (actualiza si el 'wamid' ya existe)
        const { error } = await supabase
          .from('auditoria_kapso_mensajes')
          .upsert(payload, { onConflict: 'wamid' });

        if (error) throw error;
        totalImported += validMessages.length;
      }

      // Avanzar a la siguiente página
      afterCursor = page.paging?.next;
      if (!afterCursor) {
        hasNextPage = false;
      }
    }

    return new Response(JSON.stringify({ 
      status: "success", 
      messagesImported: totalImported,
      reachedMaxLoops: loops >= MAX_LOOPS
    }), { status: 200, headers: { 'Content-Type': 'application/json' } });

  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), { status: 500 });
  }
});