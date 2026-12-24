// Mencoba Edge Function "ai" langsung ke Google, tanpa deploy dan tanpa login.
// Memakai GEMINI_API_KEY (dan AI_MODELS kalau diisi) dari file .env di folder proyek.
// Setiap percobaan memakai kuota AI. Pakai data dummy saja.
//
//   node supabase/functions/tests/coba_langsung.ts lapor_suara "belum, nanti habis makan"
//   node supabase/functions/tests/coba_langsung.ts lapor_bebas "udah minum paramex, tensi tadi pagi jam 08.00 itu 132/80"
//   node supabase/functions/tests/coba_langsung.ts pindai_etiket path/ke/foto.jpg
//   node supabase/functions/tests/coba_langsung.ts ringkasan_mingguan
//   node supabase/functions/tests/coba_langsung.ts laporan_dokter
//   node supabase/functions/tests/coba_langsung.ts penjelasan_obat "Obat ini untuk apa?"
//   node supabase/functions/tests/coba_langsung.ts ringkasan_obat "Metformin 500 mg"
//
// Mencoba satu model saja: isi AI_MODELS di terminal, misalnya AI_MODELS=gemini-3.1-flash-lite.
import { existsSync, readFileSync } from 'node:fs';
import { extname } from 'node:path';

import { tanganiPermintaan } from '../ai/handler.ts';
import { daftarModel } from '../ai/model.ts';

const env: Record<string, string> = {};
for (const baris of readFileSync('.env', 'utf8').split(/\r?\n/)) {
  const cocok = baris.match(/^([A-Z0-9_]+)=(.*)$/);
  if (cocok) env[cocok[1]] = cocok[2].trim();
}

const [fitur = 'lapor_suara', argumen] = process.argv.slice(2);

const ETIKET_CONTOH = 'APOTEK CONTOH SEHAT. AMLODIPIN 5 mg. 1 x sehari 1 tablet, pagi hari, SESUDAH makan. '
  + 'Jumlah: 30 tablet. Untuk menurunkan tekanan darah. Simpan di tempat sejuk dan kering.';

function bacaGambar(jalur: string) {
  if (!existsSync(jalur)) throw new Error(`File tidak ada: ${jalur}`);
  const tipe = { '.png': 'image/png', '.webp': 'image/webp' }[extname(jalur).toLowerCase()] ?? 'image/jpeg';
  return { gambar: readFileSync(jalur).toString('base64'), tipe_gambar: tipe };
}

const CONTOH: Record<string, () => unknown> = {
  lapor_suara: () => ({ teks: argumen ?? 'belum, nanti habis makan ya', obat: 'Amlodipin 5 mg' }),
  lapor_bebas: () => ({
    teks: argumen ?? 'hari ini udah minum obat paramex, tensi saya tadi pagi cek di jam 08.00 itu 132/80',
    sekarang: '14.30',
    obat_jadwal: ['Amlodipin 5 mg', 'Metformin 500 mg'],
  }),
  pindai_etiket: () => {
    if (!argumen) throw new Error('Beri jalur foto etiket, contoh: pindai_etiket foto.jpg');
    return bacaGambar(argumen);
  },
  ringkasan_mingguan: () => ({
    sapaan: 'Ibu',
    periode: { mulai: '2026-12-07', selesai: '2026-12-13' },
    dibuat: '2026-12-14',
    dosis: { diminum: 18, total: 21, terlewat: 3, ditunda: 2 },
    obat: [
      { nama: 'Amlodipin 5 mg', diminum: 7, total: 7, terlewat_pada: [] },
      { nama: 'Metformin 500 mg', diminum: 11, total: 14, terlewat_pada: ['Sabtu malam', 'Minggu malam', 'Rabu malam'] },
    ],
    stok: [{ nama: 'Amlodipin 5 mg', sisa_hari: 4 }, { nama: 'Metformin 500 mg', sisa_hari: 20 }],
    keluhan: [{ tanggal: '2026-12-10', isi: 'pusing pagi hari' }],
    kontrol_berikutnya: '2026-12-20',
  }),
  laporan_dokter: () => ({
    periode: { mulai: '2026-11-15', selesai: '2026-12-13' },
    kepatuhan: { diminum: 80, total: 87 },
    obat: [{ nama: 'Amlodipin 5 mg', aturan: '1x sehari pagi sesudah makan' }],
    tensi: [
      { tanggal: '2026-11-16', sistolik: 158, diastolik: 98 },
      { tanggal: '2026-11-23', sistolik: 150, diastolik: 95 },
      { tanggal: '2026-11-30', sistolik: 146, diastolik: 92 },
      { tanggal: '2026-12-07', sistolik: 152, diastolik: 94 },
      { tanggal: '2026-12-13', sistolik: 140, diastolik: 90 },
    ],
    keluhan: [{ tanggal: '2026-12-10', isi: 'pusing pagi hari' }],
    pertanyaan: ['apakah pusing pagi ada hubungannya dengan obat'],
  }),
  penjelasan_obat: () => ({ pertanyaan: argumen ?? 'Obat ini untuk apa?', teks_etiket: ETIKET_CONTOH }),
  ringkasan_obat: () => ({ obat: argumen ?? 'Amlodipin 5 mg' }),
};

if (!CONTOH[fitur]) {
  console.error(`Fitur tidak dikenal. Pilih: ${Object.keys(CONTOH).join(', ')}`);
  process.exit(1);
}

const mulai = Date.now();
const res = await tanganiPermintaan(
  new Request('http://lokal/ai', {
    method: 'POST',
    headers: { authorization: 'Bearer uji-lokal', 'content-type': 'application/json' },
    body: JSON.stringify({ fitur, masukan: CONTOH[fitur]() }),
  }),
  {
    apiKey: env.GEMINI_API_KEY,
    model: daftarModel(process.env.AI_MODELS ?? env.AI_MODELS),
    periksaPengguna: async () => 'uji-lokal',
    fetch: (input, init) => fetch(input, init),
  },
);
console.log(`\nHTTP ${res.status} dalam ${((Date.now() - mulai) / 1000).toFixed(1)} detik`);
console.log(JSON.stringify(await res.json(), null, 2));
