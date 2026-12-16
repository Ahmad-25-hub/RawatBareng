import { GalatAI } from './galat.ts';

/** Satu bagian isi pesan ke model: teks atau gambar (base64). */
export type BagianPesan =
  | { text: string }
  | { inlineData: { mimeType: string; data: string } };

export type PermintaanGemma = {
  /** Aturan untuk model (system instruction). */
  instruksi: string;
  /** Isi pesan pengguna: data, pertanyaan, atau foto. */
  bagian: BagianPesan[];
  suhu: number;
};

export type KonfigModel = {
  nama: string;
  /**
   * Cadangan terakhir (Gemini 4 Hydrogen). Dicoba paling banyak sekali, hanya
   * setelah model Gemma gagal, karena kuota gratisnya kecil (~20 request/hari).
   */
  terakhir?: boolean;
  /** Batas waktu khusus model ini. Hydrogen bisa menggantung 100+ detik sebelum 503. */
  batasMs?: number;
  /** Tambahan generationConfig khusus model ini, misalnya thinkingConfig untuk Gemini. */
  konfig?: Record<string, unknown>;
};

export type OpsiPanggilan = {
  apiKey: string;
  fetch: typeof fetch;
  tunggu: (ms: number) => Promise<void>;
  sekarang: () => number;
  /** Batas waktu seluruh percobaan. Edge Function gratis berhenti di 150 detik. */
  batasTotalMs: number;
  /** Batas waktu satu panggilan. Gemma 4 kadang butuh 45 detik karena "berpikir" dulu. */
  batasPerPanggilanMs: number;
  /** Jumlah panggilan paling banyak, termasuk pindah ke model cadangan. */
  maksPercobaan: number;
};

export type HasilGemma = { teks: string; model: string; percobaan: number };

const ALAMAT = 'https://generativelanguage.googleapis.com/v1beta/models';
/** Panggilan Gemma lagi hanya kalau masih ada waktu sebanyak ini setelah jatah cadangan terakhir. */
const WAKTU_MINIMAL_GEMMA = 20_000;

type JenisGagal = 'kuota' | 'sibuk' | 'waktu' | 'kosong' | 'ditolak' | 'diblokir';
type Gagal = { gagal: JenisGagal; pesan: string };

type BagianJawaban = { text?: string; thought?: boolean };

async function panggilSekali(
  model: KonfigModel,
  permintaan: PermintaanGemma,
  opsi: OpsiPanggilan,
  batasMs: number,
): Promise<{ teks: string } | Gagal> {
  let res: Response;
  try {
    res = await opsi.fetch(`${ALAMAT}/${encodeURIComponent(model.nama)}:generateContent`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-goog-api-key': opsi.apiKey },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: permintaan.instruksi }] },
        contents: [{ role: 'user', parts: permintaan.bagian }],
        generationConfig: {
          temperature: permintaan.suhu,
          responseMimeType: 'application/json',
          // Termasuk token "berpikir" model (sekitar 300-500 token).
          maxOutputTokens: 4096,
          ...model.konfig,
        },
      }),
      signal: AbortSignal.timeout(batasMs),
    });
  } catch (galat) {
    const habis = (galat as Error)?.name === 'TimeoutError';
    return { gagal: habis ? 'waktu' : 'sibuk', pesan: habis ? 'waktu habis' : 'jaringan gagal' };
  }

  // deno-lint-ignore no-explicit-any
  const data: any = await res.json().catch(() => null);
  if (!res.ok) {
    const pesan = `HTTP ${res.status}: ${data?.error?.message ?? 'tanpa pesan'}`;
    if (res.status === 429) return { gagal: 'kuota', pesan };
    if (res.status >= 500) return { gagal: 'sibuk', pesan };
    return { gagal: 'ditolak', pesan };
  }

  if (data?.promptFeedback?.blockReason) {
    return { gagal: 'diblokir', pesan: `diblokir: ${data.promptFeedback.blockReason}` };
  }
  const kandidat = data?.candidates?.[0];
  // Gemma 4 selalu "berpikir" dulu. Bagian berpikir ditandai thought: true dan dibuang.
  const teks = ((kandidat?.content?.parts ?? []) as BagianJawaban[])
    .filter((bagian) => !bagian.thought && typeof bagian.text === 'string')
    .map((bagian) => bagian.text)
    .join('')
    .trim();
  if (!teks) {
    const alasan = kandidat?.finishReason ?? 'tanpa alasan';
    if (['SAFETY', 'PROHIBITED_CONTENT', 'BLOCKLIST', 'SPII'].includes(alasan)) {
      return { gagal: 'diblokir', pesan: `diblokir: ${alasan}` };
    }
    return { gagal: 'kosong', pesan: `jawaban kosong: ${alasan}` };
  }
  return { teks };
}

/**
 * Memanggil model Gemma bergantian, lalu cadangan terakhir (Hydrogen).
 *
 * - 429 (kuota habis), waktu habis, jawaban kosong, atau ditolak: pindah ke
 *   model lain dan model itu tidak dicoba lagi.
 * - 5xx (model sedang ramai): pindah ke model lain; model itu boleh dicoba
 *   lagi setelah jeda yang makin panjang.
 * - Diblokir karena keamanan: berhenti, karena model lain akan menolak juga.
 * - Cadangan terakhir dicoba sekali: saat semua Gemma tertutup, saat
 *   percobaan terakhir, atau saat sisa waktu hanya cukup untuk satu panggilan.
 *   Jatah waktunya disisihkan sejak awal supaya Gemma tidak menghabiskannya.
 */
export async function panggilGemma(
  model: KonfigModel[],
  permintaan: PermintaanGemma,
  opsi: OpsiPanggilan,
): Promise<HasilGemma> {
  const utama: KonfigModel[] = [];
  for (const m of model) {
    if (m.nama && !m.terakhir && !utama.some((u) => u.nama === m.nama)) utama.push(m);
  }
  const cadangan = model.find((m) => m.nama && m.terakhir && !utama.some((u) => u.nama === m.nama)) ?? null;
  if (utama.length === 0 && !cadangan) throw new GalatAI('KONFIGURASI', 'Nama model belum diatur.');

  const mulai = opsi.sekarang();
  const sisaWaktu = () => opsi.batasTotalMs - (opsi.sekarang() - mulai);
  const ditutup = new Set<string>();
  const riwayat: { model: string; gagal: JenisGagal; pesan: string }[] = [];
  let giliran = 0;
  let cadanganDicoba = false;

  for (let percobaan = 1; percobaan <= opsi.maksPercobaan; percobaan++) {
    const tersisa = utama.filter((m) => !ditutup.has(m.nama));
    const cadanganSiap = cadangan !== null && !cadanganDicoba;
    const jatahCadangan = cadanganSiap ? Math.min(cadangan.batasMs ?? opsi.batasPerPanggilanMs, opsi.batasPerPanggilanMs) : 0;
    const sisa = sisaWaktu();
    if (sisa < 5_000) break;

    const giliranCadangan = cadanganSiap &&
      (tersisa.length === 0 || percobaan === opsi.maksPercobaan || sisa - jatahCadangan < WAKTU_MINIMAL_GEMMA);

    let pilihan: KonfigModel;
    let batas: number;
    if (giliranCadangan) {
      pilihan = cadangan;
      batas = Math.min(jatahCadangan, sisa);
      cadanganDicoba = true;
    } else {
      if (tersisa.length === 0) break;
      pilihan = tersisa[giliran % tersisa.length];
      giliran++;
      // Error 503 datang dalam hitungan detik; jeda makin panjang memberi model waktu longgar.
      const pernahDicoba = riwayat.filter((r) => r.model === pilihan.nama).length;
      if (pernahDicoba > 0) {
        await opsi.tunggu(Math.min(3_000 * pernahDicoba, Math.max(0, sisa - jatahCadangan - WAKTU_MINIMAL_GEMMA)));
      }
      batas = Math.min(pilihan.batasMs ?? opsi.batasPerPanggilanMs, sisaWaktu() - jatahCadangan);
    }
    if (batas < 5_000) break;

    const hasil = await panggilSekali(pilihan, permintaan, opsi, batas);
    if ('teks' in hasil) return { teks: hasil.teks, model: pilihan.nama, percobaan };

    riwayat.push({ model: pilihan.nama, ...hasil });
    console.warn(JSON.stringify({ ai: 'panggilan_gagal', model: pilihan.nama, percobaan, gagal: hasil.gagal, pesan: hasil.pesan }));
    if (hasil.gagal === 'diblokir') throw new GalatAI('AI_DIBLOKIR', hasil.pesan);
    if (hasil.gagal !== 'sibuk') ditutup.add(pilihan.nama);
  }

  const jenis = riwayat.map((r) => r.gagal);
  const ringkas = riwayat.map((r) => `${r.model}: ${r.pesan}`).join('; ');
  if (jenis.length > 0 && jenis.every((j) => j === 'kuota')) throw new GalatAI('KUOTA_HABIS', ringkas);
  if (jenis.length > 0 && jenis.every((j) => j === 'waktu')) throw new GalatAI('WAKTU_HABIS', ringkas);
  if (jenis.some((j) => j === 'sibuk' || j === 'waktu' || j === 'kosong' || j === 'kuota')) {
    throw new GalatAI('AI_SIBUK', ringkas);
  }
  throw new GalatAI('AI_GAGAL', ringkas || 'tidak ada panggilan');
}
