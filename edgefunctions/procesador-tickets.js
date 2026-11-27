import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { z } from "https://deno.land/x/zod@v3.22.4/mod.ts"

// 1. Esquema Zod (Eliminamos index_imagen ya que lo manejaremos por orden secuencial)
const RegistroSchema = z.object({
  registros: z.array(
    z.object({
      cliente_data: z.object({
        nombre: z.string().nullable().optional(),
        telefono: z.string().nullable().optional(),
        correo: z.string().nullable().optional(),
        codigo_postal: z.string().nullable().optional(),
        colonia: z.string().nullable().optional(),
      }).optional().default({}),
      ticket_data: z.object({
        sucursal: z.string().nullable().optional(),
        monto_total: z.number().optional().default(0.0),
        items: z.array(
          z.object({
            sku: z.string().nullable().optional(),
            nombre: z.string(),
            precio_total: z.number().optional().default(0.0)
          })
        ).optional().default([])
      }).optional().default({ sucursal: null, monto_total: 0.0, items: [] })
    })
  )
});

// 2. JSON Schema para Gemini (Simplificado, sin pedir index_imagen)
const jsonSchemaExtraction = {
  type: "OBJECT",
  properties: {
    registros: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          cliente_data: {
            type: "OBJECT",
            properties: {
              nombre: { type: "STRING", nullable: true },
              telefono: { type: "STRING", nullable: true },
              correo: { type: "STRING", nullable: true },
              codigo_postal: { type: "STRING", nullable: true },
              colonia: { type: "STRING", nullable: true }
            },
            required: ["nombre", "telefono", "correo", "codigo_postal", "colonia"]
          },
          ticket_data: {
            type: "OBJECT",
            properties: {
              sucursal: { type: "STRING", nullable: true },
              monto_total: { type: "NUMBER" },
              items: {
                type: "ARRAY",
                items: {
                  type: "OBJECT",
                  properties: {
                    sku: { type: "STRING", nullable: true },
                    nombre: { type: "STRING" },
                    precio_total: { type: "NUMBER" }
                  },
                  required: ["nombre", "precio_total"]
                }
              }
            },
            required: ["sucursal", "monto_total", "items"]
          }
        },
        required: ["cliente_data", "ticket_data"]
      }
    }
  },
  required: ["registros"]
};

serve(async (req) => {
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const geminiKey = Deno.env.get('GEMINI_API_KEY') ?? '';
  const supabase = createClient(supabaseUrl, supabaseKey);

  const { telefono } = await req.json();
  if (!telefono) return new Response("Teléfono requerido", { status: 400 });

  console.log(`=== PROCESANDO LOTE PARA PROMOVENDEDORA: ${telefono} ===`);

  // Aseguramos que los mensajes vengan ordenados cronológicamente
  const { data: mensajes, error: rpcError } = await supabase
    .from('mensajes_crudos')
    .update({ status: 'en_proceso' })
    .eq('telefono_promovendedora', telefono)
    .eq('status', 'pendiente')
    .select('*')
    .order('created_at', { ascending: true }); // GARANTÍA DE ORDEN CRONOLÓGICO

  if (rpcError || !mensajes || mensajes.length === 0) {
    console.log(`Sin mensajes pendientes para ${telefono}.`);
    return new Response(JSON.stringify({ status: "Sin datos o lote ya en proceso" }), { status: 200 });
  }

  const idsGrupo = mensajes.map(m => m.id);
  const imageUrlsKapso: string[] = [];
  const textos: string[] = [];

  for (const m of mensajes) {
    if (m.url_imagen) imageUrlsKapso.push(m.url_imagen);
    if (m.contenido) textos.push(m.contenido);
  }

  try {
    const partsPayload: any[] = [];
    const publicUrlsList: string[] = [];

    const systemPrompt = `Eres un motor experto en OCR y extracción estructurada de datos retail. Extrae la información siguiendo estrictamente estas reglas:

1. DATOS DEL CLIENTE: 
   Busca exhaustivamente en el "TEXTO DEL USUARIO" (fuera de la imagen). Extrae nombre, teléfono (10 dígitos) y CP/Colonia. 

2. PRODUCTOS Y SUCURSAL:
   - Si recibes IMÁGENES: Extrae la sucursal, el monto total y TODOS los artículos listados en el ticket de compra.
   - Si NO hay imágenes: Extrae los productos, precios y el monto total directamente del "TEXTO DEL USUARIO".

3. REGLAS CRÍTICAS PARA EXTRACCIÓN DE ARTÍCULOS (LÍNEAS MÚLTIPLES):
   En tiendas departamentales, la información de un solo artículo suele estar dividida en varias líneas o columnas. No leas solo la primera línea. 
   - CONCATENACIÓN DE NOMBRE: Si el ticket muestra una descripción principal y debajo o a los lados incluye información adicional de marca o modelo, debes CONCATENAR toda esa información en el campo del nombre del producto. El resultado final debe ser un texto unificado siguiendo esta estructura genérica: "[Descripción principal] [Marca] [Modelo/Características]".
   - EXTRACCIÓN DE SKU: Extrae cualquier código numérico (código interno de la tienda, código de barras) o modelo alfanumérico asociado directamente al artículo en el campo correspondiente al SKU. 
   - CERO ALUCINACIONES: NO adivines ni inventes SKUs o nombres basándote en tu conocimiento de internet. Si un artículo definitivamente no tiene un código impreso, déjalo como null.`;

    partsPayload.push({ text: systemPrompt });

    if (textos.length > 0) {
      partsPayload.push({ text: `TEXTO DEL USUARIO (Aquí están los datos del cliente):\n${textos.join('\n')}` });
    } else {
      partsPayload.push({ text: `TEXTO DEL USUARIO: [Sin texto proporcionado]` });
    }

    // Procesar imágenes manteniendo el orden cronológico estricto
    for (const urlKapso of imageUrlsKapso) {
      const imgRes = await fetch(urlKapso);
      
      // NUEVO: Validar que la imagen realmente se descargó antes de enviarla a Gemini
      if (!imgRes.ok) {
        throw new Error(`Fallo al descargar imagen de Kapso (HTTP ${imgRes.status}). Posible URL expirada o archivo dañado.`);
      }

      const imgBuffer = await imgRes.arrayBuffer();
      
      const nombreImg = `${crypto.randomUUID()}.jpg`;
      await supabase.storage.from('tickets').upload(nombreImg, imgBuffer, { contentType: 'image/jpeg' });
      const urlPermanente = supabase.storage.from('tickets').getPublicUrl(nombreImg).data.publicUrl;
      publicUrlsList.push(urlPermanente); // El orden de subida será el mismo orden de llegada

      const geminiUploadRes = await fetch(
        `https://generativelanguage.googleapis.com/upload/v1beta/files?key=${geminiKey}`,
        {
          method: 'POST',
          headers: {
            'X-Goog-Upload-Protocol': 'raw',
            'X-Goog-Upload-Command': 'start, upload, finalize',
            'X-Goog-Upload-Header-Content-Length': imgBuffer.byteLength.toString(),
            'X-Goog-Upload-Header-Content-Type': 'image/jpeg',
            'Content-Type': 'image/jpeg'
          },
          body: imgBuffer 
        }
      );
      
      if (geminiUploadRes.ok) {
        const uploadData = await geminiUploadRes.json();
        partsPayload.push({
          file_data: { mime_type: "image/jpeg", file_uri: uploadData.file.uri }
        });
      }
    }

    console.log("=== PAYLOAD Y PROMPT ENVIADOS A GEMINI ===");
    
    const modelos = ["gemini-3.5-flash-lite", "gemini-3.8-flash"];
    let geminiJson = null;
    let ultimoErrorGemini = null; // NUEVO: Variable para guardar el error de la API

    for (const modelo of modelos) {
      // NUEVO: si Gemini no contesta en 50 s se corta y se pasa al siguiente modelo. Sin esto, un modelo saturado puede tardar 60-140 s en responder 503 y
      // la función se cae a los ~150 s SIN registrar el fallo: los mensajes se quedan para siempre en «en_proceso».
      let resData: any;
      try {
        const geminiRes = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${modelo}:generateContent?key=${geminiKey}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              contents: [{ parts: partsPayload }],
              generationConfig: {
                response_mime_type: "application/json",
                response_schema: jsonSchemaExtraction,
                temperature: 0.1
              }
            }),
            signal: AbortSignal.timeout(50000)
          }
        );
        resData = await geminiRes.json();
      } catch (e) {
        ultimoErrorGemini = `Sin respuesta de ${modelo} en 50 s`;
        console.error(`Sin respuesta del modelo ${modelo}:`, e);
        continue;
      }

      if (resData.candidates && resData.candidates[0]) {
        geminiJson = resData;
        break; 
      } else if (resData.error) {
        // NUEVO: Capturar el error si el modelo falla
        ultimoErrorGemini = resData.error.message;
        console.error(`Rechazo del modelo ${modelo}:`, resData.error);
      }
    }

    if (!geminiJson) {
      // NUEVO: Lanzar el error real de Gemini a la base de datos
      throw new Error(`Gemini API Error: ${ultimoErrorGemini || "Modelos no disponibles"}`);
    }

    const textoIA = geminiJson.candidates[0].content.parts[0].text;
    const parsedRaw = JSON.parse(textoIA);

    const validacion = RegistroSchema.safeParse(parsedRaw);
    if (!validacion.success) {
      throw new Error(`Error de estructura Zod: ${JSON.stringify(validacion.error.format())}`);
    }

    const registros = validacion.data.registros;

    // --- CRUCE LOCAL DE SUCURSALES Y SKUs ---
    const [ { data: sucursales_asignadas }, { data: catalogo } ] = await Promise.all([
      supabase.from('promovendedora_sucursal').select('sucursal_id, sucursales (nombre)').eq('promovendedora_id', telefono),
      supabase.from('cat_productos_tienda').select('sku, nombre_producto')
    ]);

    registros.forEach((reg: any) => {
      let sucursalIdEncontrada = null;
      const nombreExtraido = reg.ticket_data?.sucursal?.trim().toUpperCase() || "";

      if (sucursales_asignadas && sucursales_asignadas.length > 0) {
        if (!nombreExtraido) {
          sucursalIdEncontrada = sucursales_asignadas[0].sucursal_id;
        } else {
          const match = sucursales_asignadas.find((s: any) => 
            s.sucursales?.nombre && 
            (nombreExtraido.includes(s.sucursales.nombre.toUpperCase()) || 
             s.sucursales.nombre.toUpperCase().includes(nombreExtraido))
          );
          sucursalIdEncontrada = match ? match.sucursal_id : sucursales_asignadas[0].sucursal_id;
        }
      }

      if (reg.ticket_data) {
        reg.ticket_data.sucursal_id = sucursalIdEncontrada;
        delete reg.ticket_data.sucursal; 
      }

      if (reg.ticket_data && reg.ticket_data.items && catalogo) {
        reg.ticket_data.items.forEach((item: any) => {
          if (item.nombre) {
            const nombreItemLower = item.nombre.toLowerCase();
            const matchCatalogo = catalogo.find(p => 
              p.nombre_producto.toLowerCase().includes(nombreItemLower) ||
              nombreItemLower.includes(p.nombre_producto.toLowerCase())
            );
            if (matchCatalogo) {
              item.sku = matchCatalogo.sku;
            }
          }
        });
      }
    });

    // 3. ASIGNACIÓN SECUENCIAL DE IMÁGENES
    const payloadDB = {
      promovendedora_id: telefono,
      mensajes_ids: idsGrupo,
      registros: registros.map((reg: any, idx: number) => {
        return {
          cliente_data: reg.cliente_data || {},
          ticket_data: reg.ticket_data || {},
          url_imagen: publicUrlsList[idx] || null 
        };
      })
    };

    const { error: errorInsercion } = await supabase.rpc('guardar_extraccion_tickets', { payload: payloadDB });
    if (errorInsercion) throw new Error(`Error transaccional SQL: ${errorInsercion.message}`);

    console.log(`Lote procesado e insertado exitosamente para ${telefono}.`);
    return new Response(JSON.stringify({ status: "OK" }), { status: 200 });

  } catch (err) {
    console.error(`Error procesando ${telefono}:`, err);
    
    for (const msgId of idsGrupo) {
      const msg = mensajes.find(m => m.id === msgId);
      const nuevosIntentos = (msg?.intentos_fallidos || 0) + 1;
      await supabase
        .from('mensajes_crudos')
        .update({ 
          status: nuevosIntentos >= 3 ? 'dlq' : 'pendiente', 
          intentos_fallidos: nuevosIntentos,
          ultimo_error: String(err)
        })
        .eq('id', msgId);
    }
    return new Response(JSON.stringify({ status: "Error", error: String(err) }), { status: 500 });
  }
});