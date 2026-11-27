import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import Papa from 'https://esm.sh/papaparse@5.4.1'

const GOOGLE_DRIVE_CSV_URL = "https://drive.google.com/uc?export=download&id=1rez8QHfQp8LRnrlybvF9bV-z9LNX-t1E"

serve(async (req) => {
  // Mini seguridad para pruebas manuales
  const authSecret = req.headers.get('x-sync-secret')
  if (authSecret !== 'SYNC_SELLOUT') {
    return new Response('No autorizado', { status: 401 })
  }

  const supabaseAdmin = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  )

  try {
    const startTime = performance.now()
    console.log("📥 Descargando CSV de Drive...")
    
    const response = await fetch(GOOGLE_DRIVE_CSV_URL)
    const text = await response.text()
    
    console.log("📝 Parseando...")
    const parsed = Papa.parse(text, {
      header: true,
      skipEmptyLines: true,
      dynamicTyping: false // Protege códigos con ceros a la izquierda
    })
    
    const rows = parsed.data as Record<string, string>[]
    console.log(`✅ CSV Parseado: ${rows.length} filas`)

    // 1. Limpiar Staging
    await supabaseAdmin.rpc('sellout_prep_staging')

    // 2. Insertar en lotes de 5,000
    console.log("🚀 Enviando a Postgres en lotes...")
    const BATCH_SIZE = 5000
    for (let i = 0; i < rows.length; i += BATCH_SIZE) {
      const batch = rows.slice(i, i + BATCH_SIZE)
      const { error } = await supabaseAdmin.rpc('sellout_load_batch', { payload: batch })
      if (error) throw error
      console.log(`Lote insertado: ${i} a ${i + batch.length}`)
    }

    // 3. Commit Final
    console.log("🔄 Haciendo el swap atómico...")
    const { error: commitError } = await supabaseAdmin.rpc('sellout_commit_sync', { expected_rows: rows.length })
    if (commitError) throw commitError

    const endTime = performance.now()
    const totalTime = ((endTime - startTime) / 1000).toFixed(2)

    return new Response(
      JSON.stringify({ 
        success: true, 
        message: `Base de datos sincronizada desde cero. Filas: ${rows.length}. Tiempo: ${totalTime} segundos.` 
      }),
      { headers: { "Content-Type": "application/json" } }
    )

  } catch (error: any) {
    console.error("❌ Error crítico:", error)
    return new Response(JSON.stringify({ error: error.message }), { status: 500, headers: { "Content-Type": "application/json" } })
  }
})