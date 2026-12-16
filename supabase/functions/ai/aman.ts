import { GalatAI } from './galat.ts';

/** Mengambil objek JSON dari jawaban model, termasuk yang dibungkus ```json. */
export function ambilJson(teks: string): Record<string, unknown> {
  let isi = teks.trim();
  const pagar = isi.match(/```(?:json)?\s*([\s\S]*?)```/i);
  if (pagar) isi = pagar[1].trim();
  const awal = isi.indexOf('{');
  const akhir = isi.lastIndexOf('}');
  if (awal < 0 || akhir < awal) {
    throw new GalatAI('JAWABAN_TIDAK_VALID', 'Jawaban AI bukan JSON.');
  }
  let hasil: unknown;
  try {
    hasil = JSON.parse(isi.slice(awal, akhir + 1));
  } catch {
    throw new GalatAI('JAWABAN_TIDAK_VALID', 'JSON dari AI rusak.');
  }
  if (!hasil || typeof hasil !== 'object' || Array.isArray(hasil)) {
    throw new GalatAI('JAWABAN_TIDAK_VALID', 'Jawaban AI bukan objek JSON.');
  }
  return hasil as Record<string, unknown>;
}

/** Pengganti kalimat AI yang menyinggung perubahan dosis (aturan dokumen konsep). */
export const PESAN_DOSIS = 'Untuk mengubah dosis atau menghentikan obat, tanyakan dulu ke dokter.';

const POLA_DOSIS = [
  /\b(tambah|tambahkan|menambah|menambahkan|kurangi|mengurangi|naikkan|menaikkan|turunkan|menurunkan|gandakan|menggandakan|lipatgandakan)\b[^.!?\n]{0,25}\b(dosis|takaran)\b/i,
  /\b(dosis|takaran)\b[^.!?\n]{0,25}\b(ditambah|dikurangi|dinaikkan|diturunkan|digandakan|dihentikan|diubah|diganti)\b/i,
  /\b(hentikan|menghentikan|berhenti|stop|setop)\b[^.!?\n]{0,15}\b(minum|konsumsi|mengonsumsi|memakai)\b[^.!?\n]{0,15}\bobat/i,
  /\b(hentikan|menghentikan|stop|setop|ganti|mengganti|tukar)\s+(obat|obatnya)\b/i,
  /\b(obat|tablet|kapsul|pil)\b[^.!?\n]{0,15}\b(dua kali lipat|lebih banyak|lebih sedikit|setengahnya)\b/i,
];

/** True kalau kalimat berisi saran mengubah dosis atau menghentikan obat. */
export function menyinggungDosis(kalimat: string): boolean {
  return POLA_DOSIS.some((pola) => pola.test(kalimat));
}

/**
 * Mengganti setiap kalimat yang menyarankan perubahan dosis dengan saran
 * bertanya ke dokter. Prompt sudah melarangnya; ini lapisan kedua.
 */
export function amankanDosis(teks: string): string {
  const kalimat = teks.split(/(?<=[.!?])\s+/).filter((k) => k.trim());
  const hasil: string[] = [];
  for (const k of kalimat) {
    const baru = menyinggungDosis(k) ? PESAN_DOSIS : k;
    if (baru === PESAN_DOSIS && hasil.at(-1) === PESAN_DOSIS) continue;
    hasil.push(baru);
  }
  return hasil.join(' ');
}

const POLA_ANGKA = /\d+(?:[.,]\d+)?/g;

function daftarAngka(teks: string): number[] {
  return (teks.match(POLA_ANGKA) ?? []).map((n) => Number(n.replace(',', '.')));
}

/**
 * Angka di tulisan AI yang tidak ada di data. Dokumen konsep: angka dihitung
 * kode, AI hanya menuliskannya. Angka 0 dan 1 selalu boleh.
 */
export function angkaAsing(tulisan: string[], data: unknown): number[] {
  const dikenal = new Set([0, 1, ...daftarAngka(JSON.stringify(data))]);
  const asing = new Set<number>();
  for (const teks of tulisan) {
    for (const angka of daftarAngka(teks)) {
      if (!dikenal.has(angka)) asing.add(angka);
    }
  }
  return [...asing];
}
