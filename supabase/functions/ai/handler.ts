import { ambilJson } from './aman.ts';
import { FITUR } from './fitur.ts';
import { GalatAI, PESAN_PENGGUNA, STATUS_HTTP } from './galat.ts';
import { aturModel, panggilModel } from './model.ts';
import type { PeriksaPengguna } from './pengguna.ts';

export type Dependensi = {
  apiKey: string | undefined;
  /** Nama model sesuai urutan dicoba; semuanya harus menerima teks dan foto. */
  model: string[];
  periksaPengguna: PeriksaPengguna;
  fetch: typeof fetch;
  tunggu?: (ms: number) => Promise<void>;
  sekarang?: () => number;
};

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type',
  'access-control-allow-methods': 'POST, OPTIONS',
};

const jsonResponse = (status: number, isi: unknown) =>
  new Response(JSON.stringify(isi), { status, headers: { ...CORS, 'content-type': 'application/json' } });

function responsGalat(galat: GalatAI) {
  // Masukan yang salah memakai pesan rinci supaya pemrogram tahu kolom mana yang keliru.
  const pesan = galat.kode === 'MASUKAN_TIDAK_VALID' ? galat.message : PESAN_PENGGUNA[galat.kode];
  return jsonResponse(STATUS_HTTP[galat.kode], { ok: false, galat: { kode: galat.kode, pesan } });
}

/**
 * Satu Edge Function untuk semua fitur AI.
 *
 * Permintaan:  POST {"fitur": "lapor_suara", "masukan": {...}}
 * Berhasil:    200 {"ok": true, "fitur", "model", "hasil": {...}}
 * Gagal:       4xx/5xx {"ok": false, "galat": {"kode", "pesan"}}
 */
export async function tanganiPermintaan(req: Request, dep: Dependensi): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return jsonResponse(405, { ok: false, galat: { kode: 'METODE', pesan: 'Pakai POST.' } });

  const mulai = Date.now();
  let namaFitur = '-';
  try {
    if (!dep.apiKey) throw new GalatAI('KONFIGURASI', 'GEMINI_API_KEY belum diisi di Edge Function Secrets.');

    const idPengguna = await dep.periksaPengguna(req.headers.get('authorization'));
    if (!idPengguna) throw new GalatAI('TIDAK_MASUK', 'Token pengguna tidak valid.');

    let isi: unknown;
    try {
      isi = await req.json();
    } catch {
      throw new GalatAI('MASUKAN_TIDAK_VALID', 'Body harus JSON.');
    }
    const body = (isi && typeof isi === 'object' ? isi : {}) as Record<string, unknown>;
    namaFitur = String(body.fitur ?? '-');
    const fitur = FITUR[namaFitur];
    if (!fitur) {
      throw new GalatAI('MASUKAN_TIDAK_VALID', `fitur harus salah satu dari: ${Object.keys(FITUR).join(', ')}.`);
    }

    const masukan = fitur.validasi(body.masukan);

    const tanpaAI = fitur.jawabTanpaAI?.(masukan);
    if (tanpaAI) {
      console.log(JSON.stringify({ ai: 'selesai', fitur: namaFitur, model: null, ms: Date.now() - mulai }));
      return jsonResponse(200, { ok: true, fitur: namaFitur, model: null, hasil: tanpaAI });
    }

    const jawaban = await panggilModel(aturModel(dep.model), fitur.permintaan(masukan), {
      apiKey: dep.apiKey,
      fetch: dep.fetch,
      tunggu: dep.tunggu ?? ((ms) => new Promise((selesai) => setTimeout(selesai, ms))),
      sekarang: dep.sekarang ?? Date.now,
      batasTotalMs: 130_000,
      batasPerPanggilanMs: 60_000,
      maksPercobaan: 6,
    });
    const hasil = fitur.olah(ambilJson(jawaban.teks), masukan);

    // Hanya metadata yang dicatat. Isi permintaan (data kesehatan) tidak pernah masuk log.
    console.log(JSON.stringify({
      ai: 'selesai', fitur: namaFitur, model: jawaban.model, percobaan: jawaban.percobaan, ms: Date.now() - mulai,
    }));
    return jsonResponse(200, { ok: true, fitur: namaFitur, model: jawaban.model, hasil });
  } catch (galat) {
    if (galat instanceof GalatAI) {
      console.warn(JSON.stringify({ ai: 'gagal', fitur: namaFitur, kode: galat.kode, pesan: galat.message, ms: Date.now() - mulai }));
      return responsGalat(galat);
    }
    console.error(JSON.stringify({ ai: 'error', fitur: namaFitur, pesan: String(galat) }));
    return responsGalat(new GalatAI('AI_GAGAL', String(galat)));
  }
}
