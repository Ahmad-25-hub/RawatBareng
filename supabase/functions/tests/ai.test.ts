// Tes Edge Function "ai" tanpa internet: Gemini dan Supabase Auth dipalsukan.
// Jalankan dari folder proyek (Node 22.18+ atau 24):
//   node --test supabase/functions/tests/
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { amankanDosis, angkaAsing, ambilJson, PESAN_DOSIS } from '../ai/aman.ts';
import { modelCadanganTerakhir, tanganiPermintaan } from '../ai/handler.ts';
import type { Dependensi } from '../ai/handler.ts';
import { buatPeriksaPengguna, kunciPublik } from '../ai/pengguna.ts';

type Panggilan = { model: string; body: Record<string, unknown> };

/** Gemini palsu: setiap panggilan mengambil satu jawaban dari antrean. */
function geminiPalsu(antrean: Array<{ status: number; teks?: string; pikir?: boolean }>) {
  const panggilan: Panggilan[] = [];
  const fetchPalsu = (async (url: string | URL | Request, init?: RequestInit) => {
    const model = String(url).match(/models\/([^:]+):/)?.[1] ?? '?';
    panggilan.push({ model, body: JSON.parse(String(init?.body)) });
    const jawaban = antrean.shift() ?? { status: 500 };
    if (jawaban.status !== 200) {
      return new Response(JSON.stringify({ error: { message: `galat ${jawaban.status}` } }), { status: jawaban.status });
    }
    const parts = [
      ...(jawaban.pikir ? [{ text: 'Pertama, saya pikirkan dulu...', thought: true }] : []),
      { text: jawaban.teks },
    ];
    return new Response(JSON.stringify({ candidates: [{ content: { parts }, finishReason: 'STOP' }] }), { status: 200 });
  }) as typeof fetch;
  return { fetchPalsu, panggilan };
}

function dep(fetchPalsu: typeof fetch, ubah: Partial<Dependensi> = {}): Dependensi {
  return {
    apiKey: 'kunci-tes',
    modelTeks: 'model-teks',
    modelVisi: 'model-visi',
    periksaPengguna: async (auth) => (auth === 'Bearer token-sah' ? 'pengguna-1' : null),
    fetch: fetchPalsu,
    tunggu: async () => {},
    ...ubah,
  };
}

const minta = (body: unknown, auth = 'Bearer token-sah') =>
  new Request('http://lokal/ai', {
    method: 'POST',
    headers: { authorization: auth, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });

const GAMBAR = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

// ---------------------------------------------------------------------------

test('AI-2: jawaban "nanti habis makan" jadi tunda 30 menit, bagian berpikir dibuang', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([
    { status: 200, pikir: true, teks: '```json\n{"maksud":"tunda","tunda_menit":null,"keluhan":null}\n```' },
  ]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'belum, nanti habis makan', obat: 'Amlodipin' } }), dep(fetchPalsu));
  const isi = await res.json();
  assert.equal(res.status, 200);
  assert.deepEqual(isi.hasil, { maksud: 'tunda', tunda_menit: 30, keluhan: null });
  assert.equal(panggilan[0].model, 'model-teks');
  assert.equal((panggilan[0].body.generationConfig as Record<string, unknown>).responseMimeType, 'application/json');
});

test('AI-2: keluhan disimpan dan maksud asing jadi tidak_jelas', async () => {
  const { fetchPalsu } = geminiPalsu([
    { status: 200, teks: '{"maksud":"keluhan","tunda_menit":null,"keluhan":"pusing"}' },
    { status: 200, teks: '{"maksud":"entah"}' },
  ]);
  const satu = await (await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'pusing, jadi belum' } }), dep(fetchPalsu))).json();
  assert.deepEqual(satu.hasil, { maksud: 'keluhan', tunda_menit: 30, keluhan: 'pusing' });
  const dua = await (await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'hmm' } }), dep(fetchPalsu))).json();
  assert.equal(dua.hasil.maksud, 'tidak_jelas');
});

const LAPORAN = {
  teks: 'hari ini udah minum obat paramex sama amlodipin, tensi saya tadi pagi cek di jam 08.00 itu 132/80',
  sekarang: '14.30',
  obat_jadwal: ['Amlodipin 5 mg', 'Metformin 500 mg'],
};

test('AI-2 lapor bebas: obat, tensi, dan jam diambil dari satu kalimat', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{
    status: 200,
    teks: JSON.stringify({
      obat: [
        { nama: 'paramex', nama_jadwal: null, jumlah: null, satuan: null, hari_lalu: 0, jam: null, waktu: null },
        { nama: 'amlodipin', nama_jadwal: 'Amlodipin 5 mg', hari_lalu: 0, jam: null, waktu: null },
      ],
      tensi: [{ atas: 132, bawah: 80, hari_lalu: 0, jam: '8:00', waktu: 'pagi' }],
      gula: [], keluhan: null, tidak_dicatat: [],
    }),
  }]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_bebas', masukan: LAPORAN }), dep(fetchPalsu));
  assert.equal(res.status, 200);
  const { hasil } = await res.json();
  assert.deepEqual(hasil.tensi, [
    { atas: 132, bawah: 80, hari_lalu: 0, jam: '08.00', jam_perkiraan: false, waktu: 'pagi', perlu_dicek: false },
  ]);
  assert.deepEqual(hasil.obat.map((o: Record<string, unknown>) => [o.nama, o.nama_jadwal, o.perlu_dicek]), [
    ['paramex', null, false],
    ['amlodipin', 'Amlodipin 5 mg', false],
  ]);
  assert.deepEqual(hasil.gula, []);
  const prompt = JSON.stringify(panggilan[0].body);
  assert.match(prompt, /Metformin 500 mg/);
  assert.match(prompt, /Sekarang jam 14\.30/);
});

test('AI-2 lapor bebas: karangan AI tidak lolos begitu saja', async () => {
  const { fetchPalsu } = geminiPalsu([{
    status: 200,
    teks: JSON.stringify({
      obat: [
        // Nama jadwal yang tidak ada di daftar dibuang; obat yang tidak terdengar ditandai.
        { nama: 'paramex', nama_jadwal: 'Paramex 500 mg', jumlah: '2', satuan: 'Tablet', hari_lalu: 99, jam: '25.00', waktu: 'pagi' },
        { nama: null, nama_jadwal: 'Metformin 500 mg' },
      ],
      // 132 dan 80 ada di kalimat, 140/90 tidak, 13/80 tidak wajar.
      tensi: [{ atas: 140, bawah: 90 }, { atas: 13, bawah: 80 }, 'rusak', null],
      gula: [{ nilai: 5000 }, { nilai: 110, keterangan: 'entah' }],
      keluhan: '  ',
      tidak_dicatat: 'bukan daftar',
    }),
  }]);
  const { hasil } = await (await tanganiPermintaan(minta({ fitur: 'lapor_bebas', masukan: LAPORAN }), dep(fetchPalsu))).json();
  assert.deepEqual(hasil.obat, [
    { nama: 'paramex', nama_jadwal: null, jumlah: 2, satuan: 'tablet', hari_lalu: 0, jam: '07.00', jam_perkiraan: true, waktu: 'pagi', perlu_dicek: false },
    { nama: null, nama_jadwal: 'Metformin 500 mg', jumlah: null, satuan: null, hari_lalu: 0, jam: null, jam_perkiraan: false, waktu: null, perlu_dicek: true },
  ]);
  assert.deepEqual(hasil.tensi, [
    { atas: 140, bawah: 90, hari_lalu: 0, jam: null, jam_perkiraan: false, waktu: null, perlu_dicek: true },
  ]);
  assert.deepEqual(hasil.gula, [
    { nilai: 110, keterangan: null, hari_lalu: 0, jam: null, jam_perkiraan: false, waktu: null, perlu_dicek: true },
  ]);
  assert.equal(hasil.keluhan, null);
  assert.deepEqual(hasil.tidak_dicatat, ['Angka tensi 13/80 tidak wajar', 'Angka gula darah 5000 tidak wajar']);
});

test('AI-2 lapor bebas: jam sekarang dan batas panjang diperiksa sebelum memanggil AI', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([]);
  for (const ubah of [{ sekarang: undefined }, { sekarang: '24.10' }, { teks: 'a'.repeat(501) }, { teks: ' ' }, { obat_jadwal: 'Amlodipin' }]) {
    const res = await tanganiPermintaan(minta({ fitur: 'lapor_bebas', masukan: { ...LAPORAN, ...ubah } }), dep(fetchPalsu));
    assert.equal(res.status, 400, JSON.stringify(ubah).slice(0, 60));
  }
  assert.equal(panggilan.length, 0);
});

test('Cadangan: 503 di model utama pindah ke model cadangan', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([
    { status: 503 },
    { status: 200, teks: '{"maksud":"sudah"}' },
  ]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu));
  const isi = await res.json();
  assert.equal(res.status, 200);
  assert.equal(isi.model, 'model-visi');
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi']);
});

test('Cadangan: 503 di kedua model, model utama dicoba sekali lagi', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([
    { status: 503 }, { status: 503 }, { status: 200, teks: '{"maksud":"sudah"}' },
  ]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu));
  assert.equal(res.status, 200);
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', 'model-teks']);
});

test('Cadangan: kuota habis di kedua model memberi 429 KUOTA_HABIS tanpa mengulang', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 429 }, { status: 429 }, { status: 200, teks: '{}' }]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu));
  const isi = await res.json();
  assert.equal(res.status, 429);
  assert.equal(isi.galat.kode, 'KUOTA_HABIS');
  assert.equal(panggilan.length, 2);
});

test('Cadangan: 503 terus-menerus memberi 503 AI_SIBUK setelah 5 percobaan dengan jeda makin panjang', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu(Array.from({ length: 6 }, () => ({ status: 503 })));
  const jeda: number[] = [];
  const res = await tanganiPermintaan(
    minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }),
    dep(fetchPalsu, { tunggu: async (ms) => { jeda.push(ms); } }),
  );
  assert.equal(res.status, 503);
  assert.equal((await res.json()).galat.kode, 'AI_SIBUK');
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', 'model-teks', 'model-visi', 'model-teks']);
  assert.deepEqual(jeda, [3_000, 3_000, 6_000]);
});

const HYDROGEN = 'gemini-4-hydrogen';

test('Cadangan terakhir: semua Gemma 503, Hydrogen dipakai di percobaan terakhir dengan thinking rendah', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([
    { status: 503 }, { status: 503 }, { status: 503 }, { status: 503 },
    { status: 200, pikir: true, teks: '{"maksud":"sudah"}' },
  ]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu, { modelTerakhir: HYDROGEN }));
  const isi = await res.json();
  assert.equal(res.status, 200);
  assert.equal(isi.model, HYDROGEN);
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', 'model-teks', 'model-visi', HYDROGEN]);
  const config = (i: number) => panggilan[i].body.generationConfig as Record<string, unknown>;
  assert.deepEqual(config(4).thinkingConfig, { thinkingLevel: 'low' });
  assert.equal(config(0).thinkingConfig, undefined, 'Gemma menolak thinkingConfig');
});

test('Cadangan terakhir: kuota kedua Gemma habis, langsung ke Hydrogen', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 429 }, { status: 429 }, { status: 200, teks: '{"maksud":"sudah"}' }]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu, { modelTerakhir: HYDROGEN }));
  assert.equal(res.status, 200);
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', HYDROGEN]);
});

test('Cadangan terakhir dicoba sekali; kalau ikut gagal hasilnya AI_SIBUK', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 429 }, { status: 429 }, { status: 503 }, { status: 200, teks: '{}' }]);
  const res = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu, { modelTerakhir: HYDROGEN }));
  assert.equal(res.status, 503);
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', HYDROGEN]);
});

test('Cadangan terakhir: jatah waktunya disisihkan saat Gemma lambat', async () => {
  const jam = { t: 0 };
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 503 }, { status: 503 }, { status: 200, teks: '{"maksud":"sudah"}' }]);
  // Setiap panggilan Gemma "makan" 50 detik dari jatah 130 detik.
  const fetchLambat = (async (url: string | URL | Request, init?: RequestInit) => {
    if (!String(url).includes(HYDROGEN)) jam.t += 50_000;
    return fetchPalsu(url, init);
  }) as typeof fetch;
  const res = await tanganiPermintaan(
    minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }),
    dep(fetchLambat, { modelTerakhir: HYDROGEN, sekarang: () => jam.t }),
  );
  assert.equal(res.status, 200);
  // Setelah 100 detik sisa 30 detik: cukup untuk Hydrogen (25 detik), tidak untuk Gemma lagi.
  assert.deepEqual(panggilan.map((p) => p.model), ['model-teks', 'model-visi', HYDROGEN]);
});

test('Secret GEMINI_FALLBACK_MODEL: kosong = Hydrogen, off = mati', () => {
  assert.equal(modelCadanganTerakhir(undefined), HYDROGEN);
  assert.equal(modelCadanganTerakhir(''), HYDROGEN);
  assert.equal(modelCadanganTerakhir('OFF'), '');
  assert.equal(modelCadanganTerakhir('gemini-lain'), 'gemini-lain');
});

test('AI-1: foto memakai model visi dulu; usulan jam dan kolom kuning dihitung kode', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{
    status: 200,
    teks: JSON.stringify({
      obat: [
        { nama: 'Amlodipin', kekuatan: '5 mg', dosis_per_minum: 1, satuan: 'Tablet', frekuensi_per_hari: 1, waktu: ['pagi'], aturan_makan: 'sesudah', jumlah: 30, yakin: 0.92 },
        { nama: 'Metformin', kekuatan: '500 mg', dosis_per_minum: 1, satuan: 'tablet', frekuensi_per_hari: 2, waktu: [], aturan_makan: null, jumlah: null, yakin: 0.8 },
        { nama: 'Buram', yakin: 0.3 },
        { kekuatan: 'tanpa nama' },
      ],
      perlu_dicek: ['jumlah Metformin tidak terbaca'],
    }),
  }]);
  const res = await tanganiPermintaan(minta({ fitur: 'pindai_etiket', masukan: { gambar: `data:image/png;base64,${GAMBAR}`, tipe_gambar: 'image/png' } }), dep(fetchPalsu));
  const { hasil } = await res.json();
  assert.equal(res.status, 200);
  assert.equal(panggilan[0].model, 'model-visi');
  const parts = (panggilan[0].body.contents as Array<{ parts: Array<Record<string, unknown>> }>)[0].parts;
  assert.deepEqual(parts[1], { inlineData: { mimeType: 'image/png', data: GAMBAR } });

  assert.equal(hasil.obat.length, 3);
  const [amlodipin, metformin, buram] = hasil.obat;
  assert.deepEqual(amlodipin.usulan_jam, ['07.00']);
  assert.equal(amlodipin.satuan, 'tablet');
  assert.deepEqual(amlodipin.kolom_perlu_dicek, []);
  assert.deepEqual(metformin.usulan_jam, ['07.00', '19.00']);
  assert.deepEqual(metformin.kolom_perlu_dicek, ['waktu', 'aturan_makan', 'jumlah']);
  assert.ok(buram.kolom_perlu_dicek.includes('nama'), 'yakin rendah menandai semua kolom');
  assert.match(hasil.catatan, /apoteker/);
});

test('AI-1: gambar wajib, tipe dan ukuran diperiksa', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([]);
  const tanpa = await tanganiPermintaan(minta({ fitur: 'pindai_etiket', masukan: {} }), dep(fetchPalsu));
  assert.equal(tanpa.status, 400);
  const tipe = await tanganiPermintaan(minta({ fitur: 'pindai_etiket', masukan: { gambar: GAMBAR, tipe_gambar: 'image/gif' } }), dep(fetchPalsu));
  assert.equal(tipe.status, 400);
  const besar = await tanganiPermintaan(minta({ fitur: 'pindai_etiket', masukan: { gambar: 'A'.repeat(4_000_004) } }), dep(fetchPalsu));
  assert.equal(besar.status, 400);
  assert.equal(panggilan.length, 0);
});

const RINGKASAN = {
  sapaan: 'Ibu',
  periode: { mulai: '2026-12-07', selesai: '2026-12-13' },
  dosis: { diminum: 18, total: 21, terlewat: 3 },
  obat: [{ nama: 'Amlodipin', diminum: 6, total: 7, terlewat_pada: ['Sabtu malam'] }],
  stok: [{ nama: 'Amlodipin', sisa_hari: 4 }],
};

test('AI-3: persen dihitung kode, angka asing dan saran dosis ditangani', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{
    status: 200,
    teks: JSON.stringify({
      ringkasan: 'Minggu ini Ibu minum 18 dari 21 dosis (86%). Obat malam terlewat 5 kali. Stok Amlodipin habis 4 hari lagi.',
      saran: ['Majukan jam pengingat malam.', 'Kurangi dosis Amlodipin menjadi setengah.'],
    }),
  }]);
  const res = await tanganiPermintaan(minta({ fitur: 'ringkasan_mingguan', masukan: RINGKASAN }), dep(fetchPalsu));
  const { hasil } = await res.json();
  assert.equal(res.status, 200);
  assert.equal(hasil.angka.persen_diminum, 86);
  assert.deepEqual(hasil.saran, ['Majukan jam pengingat malam.', PESAN_DOSIS]);
  assert.deepEqual(hasil.perlu_dicek, ['Angka 5 tidak ada di data. Periksa kembali kalimatnya.']);
  // Data yang dikirim ke AI sudah memuat angka hasil hitungan kode.
  const prompt = JSON.stringify(panggilan[0].body);
  assert.match(prompt, /persen_diminum/);
  assert.match(prompt, /jumlah_hari/);
});

test('AI-3: nama pasien ditolak lewat sapaan, diminum > total ditolak', async () => {
  const { fetchPalsu } = geminiPalsu([]);
  const nama = await tanganiPermintaan(minta({ fitur: 'ringkasan_mingguan', masukan: { ...RINGKASAN, sapaan: 'Bu Siti' } }), dep(fetchPalsu));
  assert.equal(nama.status, 400);
  const lebih = await tanganiPermintaan(minta({ fitur: 'ringkasan_mingguan', masukan: { ...RINGKASAN, dosis: { diminum: 22, total: 21, terlewat: 0 } } }), dep(fetchPalsu));
  assert.equal(lebih.status, 400);
});

test('AI-4: statistik tensi dihitung kode dan ikut dikirim ke aplikasi', async () => {
  const { fetchPalsu } = geminiPalsu([{
    status: 200,
    teks: JSON.stringify({
      kepatuhan: 'Pasien minum 80 dari 90 dosis (89%).',
      tren: 'Tensi turun dari 160/100 menjadi 140/90, rata-rata 150/95.',
      keluhan: ['10 Desember: pusing pagi hari'],
      pertanyaan_untuk_dokter: ['Apakah tensi saya sudah cukup terkontrol?', 'Bolehkah obatnya dihentikan saja?'],
    }),
  }]);
  const res = await tanganiPermintaan(minta({
    fitur: 'laporan_dokter',
    masukan: {
      periode: { mulai: '2026-11-15', selesai: '2026-12-13' },
      kepatuhan: { diminum: 80, total: 90 },
      tensi: [
        { tanggal: '2026-12-13', sistolik: 140, diastolik: 90 },
        { tanggal: '2026-11-15', sistolik: 160, diastolik: 100 },
      ],
      keluhan: [{ tanggal: '2026-12-10', isi: 'pusing pagi hari' }],
    },
  }), dep(fetchPalsu));
  const { hasil } = await res.json();
  assert.equal(res.status, 200);
  assert.equal(hasil.angka.kepatuhan.persen, 89);
  assert.equal(hasil.angka.tensi.rata_sistolik, 150);
  assert.equal(hasil.angka.tensi.rata_diastolik, 95);
  assert.deepEqual(hasil.angka.tensi.awal, { tanggal: '2026-11-15', sistolik: 160, diastolik: 100 });
  assert.deepEqual(hasil.perlu_dicek, []);
  // Pertanyaan soal obat ditujukan ke dokter, jadi tetap dibawa.
  assert.deepEqual(hasil.pertanyaan_untuk_dokter, ['Apakah tensi saya sudah cukup terkontrol?', 'Bolehkah obatnya dihentikan saja?']);
});

test('AI-5: pertanyaan interaksi dijawab tetap tanpa memanggil AI', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([]);
  const res = await tanganiPermintaan(minta({
    fitur: 'penjelasan_obat',
    masukan: { pertanyaan: 'Boleh diminum bersamaan dengan obat lain?', teks_etiket: 'Amlodipin 5 mg' },
  }), dep(fetchPalsu));
  const isi = await res.json();
  assert.equal(res.status, 200);
  assert.equal(isi.model, null);
  assert.match(isi.hasil.jawaban, /apoteker/);
  assert.equal(panggilan.length, 0);
});

test('AI-5: tidak tercantum memakai jawaban baku; tanpa etiket ditolak', async () => {
  const { fetchPalsu } = geminiPalsu([{ status: 200, teks: '{"jawaban":"Mungkin aman untuk ibu hamil.","tercantum":false}' }]);
  const res = await tanganiPermintaan(minta({
    fitur: 'penjelasan_obat',
    masukan: { pertanyaan: 'Aman untuk ibu hamil?', teks_etiket: 'Amlodipin 5 mg. Untuk menurunkan tekanan darah.' },
  }), dep(fetchPalsu));
  const { hasil } = await res.json();
  assert.deepEqual(hasil, { jawaban: 'Informasi itu tidak tercantum di etiket. Silakan tanyakan ke apoteker.', tercantum: false });

  const tanpaEtiket = await tanganiPermintaan(minta({ fitur: 'penjelasan_obat', masukan: { pertanyaan: 'Untuk apa?' } }), dep(fetchPalsu));
  assert.equal(tanpaEtiket.status, 400);
});

test('Keamanan: tanpa login 401, tanpa API key 500, fitur asing 400, JSON rusak 502', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 200, teks: 'maaf, saya tidak bisa' }]);
  const tanpaLogin = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }, 'Bearer sb_publishable_xxx'), dep(fetchPalsu));
  assert.equal(tanpaLogin.status, 401);
  const tanpaKunci = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu, { apiKey: undefined }));
  assert.equal(tanpaKunci.status, 500);
  const asing = await tanganiPermintaan(minta({ fitur: 'ramal_cuaca', masukan: {} }), dep(fetchPalsu));
  assert.equal(asing.status, 400);
  assert.equal(panggilan.length, 0, 'belum ada panggilan ke AI');
  const rusak = await tanganiPermintaan(minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } }), dep(fetchPalsu));
  assert.equal(rusak.status, 502);
  assert.equal((await rusak.json()).galat.kode, 'JAWABAN_TIDAK_VALID');
});

test('Metode: OPTIONS untuk CORS, GET ditolak', async () => {
  const { fetchPalsu } = geminiPalsu([]);
  const opsi = await tanganiPermintaan(new Request('http://lokal/ai', { method: 'OPTIONS' }), dep(fetchPalsu));
  assert.equal(opsi.status, 204);
  assert.equal(opsi.headers.get('access-control-allow-origin'), '*');
  const get = await tanganiPermintaan(new Request('http://lokal/ai'), dep(fetchPalsu));
  assert.equal(get.status, 405);
});

// ---------------------------------------------------------------------------

test('amankanDosis: hanya kalimat yang mengubah dosis yang diganti', () => {
  assert.equal(amankanDosis('Obat ini untuk menurunkan tekanan darah. Jangan lupa minum obat sesuai jadwal.'),
    'Obat ini untuk menurunkan tekanan darah. Jangan lupa minum obat sesuai jadwal.');
  assert.equal(amankanDosis('Sebaiknya hentikan obat ini. Tambahkan dosis jadi dua tablet.'), PESAN_DOSIS);
  assert.equal(amankanDosis('Minum air lebih banyak.'), 'Minum air lebih banyak.');
  assert.equal(amankanDosis('Majukan jam minum obat malam.'), 'Majukan jam minum obat malam.');
});

test('angkaAsing dan ambilJson', () => {
  assert.deepEqual(angkaAsing(['18 dari 21 dosis, 85,7%'], { a: 18, b: 21, c: 85.7 }), []);
  assert.deepEqual(angkaAsing(['19 dari 21'], { a: 18, b: 21 }), [19]);
  assert.deepEqual(ambilJson('Ini jawabannya:\n```json\n{"a":1}\n```'), { a: 1 });
  assert.throws(() => ambilJson('[1,2]'));
});

test('Pemeriksa pengguna memakai Supabase Auth dan kunci publik baru', async () => {
  const diminta: Array<{ url: string; headers: Record<string, string> }> = [];
  const periksa = buatPeriksaPengguna({
    supabaseUrl: 'https://proyek.supabase.co',
    apikey: kunciPublik('{"default":"sb_publishable_abc"}', 'anon-lama'),
    fetch: (async (url: string, init: RequestInit) => {
      diminta.push({ url: String(url), headers: init.headers as Record<string, string> });
      const sah = (init.headers as Record<string, string>).authorization === 'Bearer jwt-sah';
      return new Response(JSON.stringify(sah ? { id: 'uuid-1' } : { msg: 'invalid' }), { status: sah ? 200 : 401 });
    }) as typeof fetch,
  });
  assert.equal(await periksa('Bearer jwt-sah'), 'uuid-1');
  assert.equal(await periksa('Bearer palsu'), null);
  assert.equal(await periksa(null), null);
  assert.equal(diminta[0].url, 'https://proyek.supabase.co/auth/v1/user');
  assert.equal(diminta[0].headers.apikey, 'sb_publishable_abc');
  assert.equal(kunciPublik(undefined, 'anon-lama'), 'anon-lama');
});
