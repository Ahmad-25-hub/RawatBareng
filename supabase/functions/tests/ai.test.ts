// Tes Edge Function "ai" tanpa internet: Gemini dan Supabase Auth dipalsukan.
// Jalankan dari folder proyek (Node 22.18+ atau 24):
//   node --test supabase/functions/tests/
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { amankanDosis, angkaAsing, ambilJson, menyebutTakaran, PESAN_DOSIS, PESAN_TAKARAN } from '../ai/aman.ts';
import { tanganiPermintaan } from '../ai/handler.ts';
import type { Dependensi } from '../ai/handler.ts';
import { daftarModel, MODEL_BAWAAN } from '../ai/model.ts';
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
    model: MODEL_BAWAAN,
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

const [LITE_35, LITE_31, HYDROGEN, GEMMA] = MODEL_BAWAAN;
const SUDAH = { status: 200, teks: '{"maksud":"sudah"}' };
const laporSudah = () => minta({ fitur: 'lapor_suara', masukan: { teks: 'sudah' } });

test('Model: Flash-Lite dipakai pertama dan cukup satu panggilan', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([SUDAH]);
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu));
  assert.equal((await res.json()).model, 'gemini-3.5-flash-lite');
  assert.equal(panggilan.length, 1);
});

test('Model: 503 langsung pindah ke model berikutnya tanpa jeda', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 503 }, SUDAH]);
  const jeda: number[] = [];
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu, { tunggu: async (ms) => { jeda.push(ms); } }));
  assert.equal(res.status, 200);
  assert.equal((await res.json()).model, LITE_31);
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_35, LITE_31]);
  assert.deepEqual(jeda, []);
});

test('Model: semua ramai, Flash-Lite diulang, Hydrogen sekali saja, Gemma paling akhir', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([...Array.from({ length: 5 }, () => ({ status: 503 })), { ...SUDAH, pikir: true }]);
  const jeda: number[] = [];
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu, { tunggu: async (ms) => { jeda.push(ms); } }));
  assert.equal(res.status, 200);
  assert.equal((await res.json()).model, GEMMA);
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_35, LITE_31, HYDROGEN, LITE_35, LITE_31, GEMMA]);
  assert.deepEqual(jeda, [3_000, 3_000]);
  // "minimal" ditolak Hydrogen, "low" ditolak Gemma.
  const berpikir = panggilan.map((p) => (p.body.generationConfig as Record<string, unknown>).thinkingConfig);
  assert.deepEqual(berpikir[0], { thinkingLevel: 'low' });
  assert.deepEqual(berpikir[2], { thinkingLevel: 'low' });
  assert.deepEqual(berpikir[5], { thinkingLevel: 'minimal' });
});

test('Model: 503 terus-menerus memberi AI_SIBUK setelah 6 percobaan', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu(Array.from({ length: 9 }, () => ({ status: 503 })));
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu));
  assert.equal(res.status, 503);
  assert.equal((await res.json()).galat.kode, 'AI_SIBUK');
  assert.equal(panggilan.length, 6);
});

test('Model: yang kuotanya habis dilewati sesuai urutan, tidak diulang', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 429 }, { status: 429 }, { status: 429 }, SUDAH]);
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu));
  assert.equal(res.status, 200);
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_35, LITE_31, HYDROGEN, GEMMA]);
});

test('Model: Flash-Lite yang menggantung dilewati lalu boleh diulang', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 503 }, { status: 503 }, SUDAH]);
  let pertama = true;
  const fetchGantung = (async (url: string | URL | Request, init?: RequestInit) => {
    if (pertama) {
      pertama = false;
      panggilan.push({ model: LITE_35, body: {} });
      throw new DOMException('habis', 'TimeoutError');
    }
    return fetchPalsu(url, init);
  }) as typeof fetch;
  const res = await tanganiPermintaan(laporSudah(), dep(fetchGantung));
  assert.equal(res.status, 200);
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_35, LITE_31, HYDROGEN, LITE_35]);
});

test('Model: kuota semua model habis memberi 429 KUOTA_HABIS', async () => {
  const { fetchPalsu, panggilan } = geminiPalsu(Array.from({ length: 6 }, () => ({ status: 429 })));
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu));
  assert.equal(res.status, 429);
  assert.equal((await res.json()).galat.kode, 'KUOTA_HABIS');
  assert.equal(panggilan.length, 4);
});

test('Model: jatah waktu cadangan terakhir disisihkan saat model utama lambat', async () => {
  const jam = { t: 0 };
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 503 }, { status: 503 }, SUDAH]);
  const fetchLambat = (async (url: string | URL | Request, init?: RequestInit) => {
    if (!String(url).includes(GEMMA)) jam.t += 35_000;
    return fetchPalsu(url, init);
  }) as typeof fetch;
  const res = await tanganiPermintaan(laporSudah(), dep(fetchLambat, { sekarang: () => jam.t }));
  assert.equal(res.status, 200);
  // Setelah 70 detik sisa 60 detik: di luar jatah Gemma (45 detik) tidak cukup untuk model utama lagi.
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_35, LITE_31, GEMMA]);
});

test('Secret AI_MODELS: kosong = bawaan, isi = urutan sendiri; satu model saja tetap jalan', async () => {
  assert.deepEqual(daftarModel(undefined), MODEL_BAWAAN);
  assert.deepEqual(daftarModel(' , '), MODEL_BAWAAN);
  assert.deepEqual(daftarModel('model-a, model-b,model-a'), ['model-a', 'model-b']);
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 503 }, SUDAH]);
  const res = await tanganiPermintaan(laporSudah(), dep(fetchPalsu, { model: [LITE_31] }));
  assert.equal(res.status, 200);
  assert.deepEqual(panggilan.map((p) => p.model), [LITE_31, LITE_31]);
});

test('AI-1: foto dikirim ke model; usulan jam dan kolom kuning dihitung kode', async () => {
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

test('AI-3: hari menuju kontrol dihitung dari hari ringkasan dibuat', async () => {
  const kirim = async (ubah: Record<string, unknown>) => {
    const { fetchPalsu, panggilan } = geminiPalsu([{ status: 200, teks: '{"ringkasan":"Baik.","saran":[]}' }]);
    const masukan = { ...RINGKASAN, periode: { mulai: '2026-12-17', selesai: '2026-12-23' }, kontrol_berikutnya: '2026-12-27', ...ubah };
    const res = await tanganiPermintaan(minta({ fitur: 'ringkasan_mingguan', masukan }), dep(fetchPalsu));
    const isi = panggilan[0]?.body.contents as Array<{ parts: Array<{ text: string }> }> | undefined;
    return { status: res.status, prompt: isi?.[0].parts[0].text ?? '' };
  };
  const baru = await kirim({ dibuat: '2026-12-24' });
  assert.match(baru.prompt, /"hari_lagi":\s*3\b/);
  assert.match(baru.prompt, /"7 hari terakhir"/);
  // Aplikasi versi lama tidak mengirim "dibuat".
  const lama = await kirim({});
  assert.match(lama.prompt, /"hari_lagi":\s*4\b/);
  assert.match(lama.prompt, /"minggu ini"/);
  assert.equal((await kirim({ dibuat: '2026-12-22' })).status, 400);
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

const tanyaObat = async (teks: string, masukan: Record<string, unknown>, fitur = 'penjelasan_obat') => {
  const { fetchPalsu, panggilan } = geminiPalsu([{ status: 200, teks }]);
  const res = await tanganiPermintaan(minta({ fitur, masukan }), dep(fetchPalsu));
  return { status: res.status, isi: await res.json(), panggilan };
};

test('AI-5: jawaban dari etiket, dari pengetahuan umum, dan yang tidak diketahui dibedakan', async () => {
  const etiket = { pertanyaan: 'Berapa kali?', obat: 'Amlodipin 5 mg', teks_etiket: 'Amlodipin 5 mg. 1 x sehari 1 tablet.' };
  const dariEtiket = await tanyaObat('{"sumber":"etiket","jawaban":"Diminum 1 kali sehari 1 tablet."}', etiket);
  assert.deepEqual(dariEtiket.isi.hasil, { jawaban: 'Diminum 1 kali sehari 1 tablet.', tercantum: true, sumber: 'etiket' });

  const umum = await tanyaObat('{"sumber":"umum","jawaban":"Amlodipin 5 mg menurunkan tekanan darah."}', { pertanyaan: 'Untuk apa?', obat: 'Amlodipin 5 mg' });
  assert.deepEqual(umum.isi.hasil, { jawaban: 'Amlodipin 5 mg menurunkan tekanan darah.', tercantum: false, sumber: 'umum' });

  // AI mengaku membaca etiket padahal tidak ada: dianggap umum, takarannya dibuang.
  const mengaku = await tanyaObat('{"sumber":"etiket","jawaban":"Menurunkan tekanan darah. Minum 5 mg sekali sehari."}', { pertanyaan: 'Untuk apa?', obat: 'Amlodipin 5 mg' });
  assert.deepEqual(mengaku.isi.hasil, { jawaban: `Menurunkan tekanan darah. ${PESAN_TAKARAN}`, tercantum: false, sumber: 'umum' });

  const interaksi = await tanyaObat('{"sumber":"interaksi","jawaban":"Aman kok."}', { pertanyaan: 'Boleh bareng paramex?', obat: 'Amlodipin' });
  assert.equal(interaksi.isi.hasil.sumber, 'apoteker');
  assert.doesNotMatch(interaksi.isi.hasil.jawaban, /Aman kok/);

  const tidakTahu = await tanyaObat('{"sumber":"tidak_tahu","jawaban":"Mungkin vitamin."}', { pertanyaan: 'Untuk apa?', obat: 'Xyzabc' });
  assert.deepEqual(tidakTahu.isi.hasil, { jawaban: 'Saya tidak punya informasi yang pasti soal itu. Silakan tanyakan ke apoteker.', tercantum: false, sumber: 'apoteker' });

  const kosong = await tanyaObat('{}', { pertanyaan: 'Untuk apa?' });
  assert.equal(kosong.status, 400);
  assert.equal(kosong.panggilan.length, 0);
});

test('AI-5 ringkasan: tanpa etiket tidak ada takaran dan tidak ada yang ditandai dari etiket', async () => {
  const jawaban = JSON.stringify({
    dikenal: true,
    nama: 'Amlodipin',
    kegunaan: 'Membantu menurunkan tekanan darah.',
    cara_minum: 'Bisa sebelum atau sesudah makan. Biasanya 5-10 mg sekali sehari.',
    efek_samping: ['pusing', 'kaki bengkak', 'pusing'],
    perhatian: ['Jangan menghentikan obat ini sendiri.', 'Maksimal dua tablet.', 'Bangun perlahan kalau pusing.'],
    dari_etiket: ['kegunaan'],
  });
  const tanpa = await tanyaObat(jawaban, { obat: 'Amlodipin 5 mg' }, 'ringkasan_obat');
  assert.equal(tanpa.status, 200);
  assert.deepEqual(tanpa.isi.hasil, {
    dikenal: true,
    nama: 'Amlodipin 5 mg',
    kegunaan: 'Membantu menurunkan tekanan darah.',
    cara_minum: `Bisa sebelum atau sesudah makan. ${PESAN_TAKARAN}`,
    efek_samping: ['pusing', 'kaki bengkak'],
    perhatian: [PESAN_DOSIS, 'Bangun perlahan kalau pusing.'],
    dari_etiket: [],
  });

  // Dengan foto: kolom dari etiket boleh menyebut takaran, kolom lain tetap tidak.
  const dengan = await tanyaObat(
    JSON.stringify({ ...JSON.parse(jawaban), cara_minum: '1 tablet sesudah makan.', kegunaan: 'Menurunkan tensi. Minum 5 mg.', dari_etiket: ['cara_minum', 'asing'] }),
    { gambar: GAMBAR, tipe_gambar: 'image/png' },
    'ringkasan_obat',
  );
  assert.equal(dengan.isi.hasil.nama, 'Amlodipin');
  assert.equal(dengan.isi.hasil.cara_minum, '1 tablet sesudah makan.');
  assert.equal(dengan.isi.hasil.kegunaan, `Menurunkan tensi. ${PESAN_TAKARAN}`);
  assert.deepEqual(dengan.isi.hasil.dari_etiket, ['cara_minum']);
});

test('AI-5 ringkasan: obat yang tidak dikenal tidak ditebak', async () => {
  const { isi } = await tanyaObat('{"dikenal":false,"kegunaan":"Mungkin vitamin."}', { obat: 'Xyzabc' }, 'ringkasan_obat');
  assert.equal(isi.hasil.dikenal, false);
  assert.equal(isi.hasil.kegunaan, null);
  const rusak = await tanyaObat('{"dikenal":true}', { obat: 'Amlodipin' }, 'ringkasan_obat');
  assert.equal(rusak.status, 502);
});

test('menyebutTakaran: angka dosis kena, angka lain tidak', () => {
  for (const k of ['Minum 500 mg.', 'Cukup dua tablet.', 'Diminum 2-3 kali sehari.', 'Minum sekali sehari.', 'Ulangi tiap 8 jam.', '3 x sehari']) {
    assert.equal(menyebutTakaran(k, null), true, k);
  }
  for (const k of ['Diminum 30 menit sebelum makan.', 'Obat ini punya dua kegunaan.', 'Jangan digandakan.', 'Minum setiap hari di jam yang sama.']) {
    assert.equal(menyebutTakaran(k, null), false, k);
  }
  assert.equal(menyebutTakaran('Amlodipin 5 mg menurunkan tensi.', 'amlodipin 5 mg'), false);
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
