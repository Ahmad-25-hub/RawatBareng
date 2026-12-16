// Edge Function "ai": pintu tunggal semua fitur AI RawatBareng (AI-1 sampai AI-5).
// Kunci Gemini hanya ada di sini (Edge Function Secrets), tidak pernah di aplikasi.
// Panduan: docs/edge_function_ai.md

import { modelCadanganTerakhir, tanganiPermintaan } from './handler.ts';
import { buatPeriksaPengguna, kunciPublik } from './pengguna.ts';

// Dibungkus supaya fetch selalu dipanggil dengan `this` bawaan.
const ambil: typeof fetch = (input, init) => fetch(input, init);

const periksaPengguna = buatPeriksaPengguna({
  supabaseUrl: Deno.env.get('SUPABASE_URL') ?? '',
  apikey: kunciPublik(Deno.env.get('SUPABASE_PUBLISHABLE_KEYS'), Deno.env.get('SUPABASE_ANON_KEY')),
  fetch: ambil,
});

Deno.serve((req) =>
  tanganiPermintaan(req, {
    apiKey: Deno.env.get('GEMINI_API_KEY'),
    modelTeks: Deno.env.get('GEMMA_MODEL') || 'gemma-4-26b-a4b-it',
    modelVisi: Deno.env.get('GEMMA_VISION_MODEL') || 'gemma-4-31b-it',
    modelTerakhir: modelCadanganTerakhir(Deno.env.get('GEMINI_FALLBACK_MODEL')),
    periksaPengguna,
    fetch: ambil,
  })
);
