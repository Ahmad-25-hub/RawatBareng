import { ambilJson } from './aman.ts';
import { FITUR } from './fitur.ts';
import { GalatAI, PESAN_PENGGUNA, STATUS_HTTP } from './galat.ts';
import { panggilGemma } from './gemma.ts';
import type { KonfigModel } from './gemma.ts';
import type { PeriksaPengguna } from './pengguna.ts';

/**
 * Hydrogen yang sedang ramai bisa menggantung 100+ detik sebelum menjawab 503
 * (diuji 16 Des 2026), jadi waktunya dibatasi.
 */
const BATAS_CADANGAN_TERAKHIR_MS = 25_000;

/** Nilai secret GEMINI_FALLBACK_MODEL: kosong berarti Hydrogen, "off" berarti tanpa cadangan terakhir. */
export function modelCadanganTerakhir(nilai: string | undefined): string {
  const isi = nilai?.trim() ?? '';
  if (isi.toLowerCase() === 'off') return '';
  return isi || 'gemini-4-hydrogen';
}

export type Dependensi = {
  apiKey: string | undefined;
  /** Model untuk fitur teks (AI-2, AI-3, AI-4, AI-5 tanpa foto). */
  modelTeks: string;
  /** Model untuk fitur dengan foto (AI-1, AI-5 dengan foto). */
  modelVisi: string;
  /** Cadangan terakhir saat semua Gemma gagal (Gemini 4 Hydrogen). Kosong = tidak dipakai. */
  modelTerakhir?: string;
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

    const urutanModel: KonfigModel[] = (fitur.pakaiGambar(masukan) ? [dep.modelVisi, dep.modelTeks] : [dep.modelTeks, dep.modelVisi])
      .map((nama) => ({ nama }));
    if (dep.modelTerakhir) {
      urutanModel.push({
        nama: dep.modelTerakhir,
        terakhir: true,
        batasMs: BATAS_CADANGAN_TERAKHIR_MS,
        // Model Gemini menerima thinkingLevel (Gemma menolaknya); "low" supaya cepat.
        konfig: dep.modelTerakhir.startsWith('gemini') ? { thinkingConfig: { thinkingLevel: 'low' } } : undefined,
      });
    }
    const jawaban = await panggilGemma(urutanModel, fitur.permintaan(masukan), {
      apiKey: dep.apiKey,
      fetch: dep.fetch,
      tunggu: dep.tunggu ?? ((ms) => new Promise((selesai) => setTimeout(selesai, ms))),
      sekarang: dep.sekarang ?? Date.now,
      batasTotalMs: 130_000,
      batasPerPanggilanMs: 60_000,
      maksPercobaan: 5,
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
