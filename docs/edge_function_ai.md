# Edge Function AI

Semua fitur AI (AI-1 sampai AI-5) lewat satu Supabase Edge Function bernama `ai`
di `supabase/functions/ai/`. Aplikasi tidak pernah memanggil Google langsung:
kunci Gemini hanya ada di Edge Function Secrets.

| File | Isi |
|---|---|
| `index.ts` | Pintu masuk Deno, membaca secrets |
| `handler.ts` | Alur permintaan: cek login, cek masukan, panggil AI, kirim hasil |
| `pengguna.ts` | Memastikan pemanggil sudah login (bukan sekadar membawa publishable key) |
| `model.ts` | Urutan model AI, aturan tiap model, dan perpindahan ke model cadangan |
| `fitur.ts` | Prompt, pemeriksaan masukan, dan pemeriksaan JSON tiap fitur |
| `aman.ts` | Penyaring kalimat soal dosis dan pemeriksa angka |

## Model

Semua fitur, teks maupun foto, memakai urutan yang sama:

| Urutan | Model | Batas waktu | Alasan |
|---|---|---|---|
| 1 | `gemini-3.5-flash-lite` | 15 detik | Paling cepat, biasanya 1–5 detik |
| 2 | `gemini-3.1-flash-lite` | 15 detik | Hampir sama cepat, kuotanya terpisah |
| 3 | `gemini-4-hydrogen` | 25 detik | 5–10 detik, kuota gratis kecil (sekitar 20 request per hari) |
| 4 | `gemma-4-26b-a4b-it` | 45 detik | Kuota gratis paling besar, tetapi sering 503 (ramai) |

Diukur 23 Des 2026 dengan prompt aplikasi ini: Gemma 4 hanya menjawab 3 dari
21 panggilan, karena itu tidak lagi menjadi model utama. Kuota gratis
Flash-Lite sekitar 500 request per hari per model menurut situs pihak ketiga;
angka pastinya ada di dashboard Google AI Studio.

Paling banyak 6 panggilan dalam 130 detik (batas Edge Function gratis 150 detik):

1. Model yang menjawab 503 (ramai) atau terlalu lama dilewati. Setelah tiga
   model pertama dicoba, Flash-Lite diulang sekali lagi dengan jeda 3 detik.
2. Model yang menjawab 429 (kuota habis) tidak dicoba lagi. Hydrogen dicoba
   paling banyak sekali supaya kuotanya hemat.
3. Gemma dicoba sekali di akhir, dan jatah waktunya disisihkan sejak awal.

Untuk memakai urutan lain tanpa mengubah kode, isi secret `AI_MODELS` dengan
nama model dipisah koma. Semua model harus menerima foto. Secret lama
`GEMMA_MODEL`, `GEMMA_VISION_MODEL`, dan `GEMINI_FALLBACK_MODEL` tidak dibaca
lagi dan boleh dihapus.

Kolom `model` di hasil menyebut model yang akhirnya menjawab.

## Pasang (sekali, pemilik proyek Supabase)

1. **Secrets.** Dashboard Supabase → Edge Functions → Secrets, tambahkan
   `GEMINI_API_KEY` (nilainya sama dengan di `.env`). `AI_MODELS` boleh tidak
   diisi. Lewat CLI:

   ```
   npx supabase login
   npx supabase secrets set GEMINI_API_KEY=isi_kunci --project-ref <project-ref>
   ```

2. **Deploy** dari folder proyek:

   ```
   npx supabase functions deploy ai --project-ref <project-ref>
   ```

   `<project-ref>` adalah bagian depan Project URL (`https://<project-ref>.supabase.co`).
   Biarkan **Verify JWT** menyala (bawaan).

3. Cek di Dashboard → Edge Functions → `ai` → Logs. Log hanya berisi nama fitur,
   model, dan lama proses; isi data kesehatan tidak pernah dicatat.

## Memanggil dari Flutter

Pengguna harus sudah login: `supabase_flutter` otomatis mengirim token sesinya.

```dart
try {
  final res = await Supabase.instance.client.functions.invoke('ai', body: {
    'fitur': 'lapor_suara',
    'masukan': {'teks': transkrip, 'obat': 'Amlodipin 5 mg'},
  });
  final hasil = res.data['hasil']; // {maksud, tunda_menit, keluhan}
} on FunctionException catch (e) {
  // e.status: 429 kuota habis, 503 AI sibuk, 504 terlalu lama, dst.
  // e.details['galat']['pesan'] aman ditampilkan ke pengguna.
  // Selalu sediakan jalan manual: ketik jadwal, tekan tombol.
}
```

Satu jawaban biasanya butuh beberapa detik, tetapi bisa sampai 2 menit saat
semua model ramai. Tampilkan tanda tunggu dan tombol "Isi manual".

Di aplikasi sudah ada `AiService` (`lib/services/ai_service.dart`) yang
membungkus panggilan ini: batas tunggu 160 detik, dan semua galat diubah jadi
`AiException` dengan pesan yang aman ditampilkan. Fitur AI berikutnya cukup
menambah satu method di sana.

### AI-1 di aplikasi

| File | Isi |
|---|---|
| `lib/services/ai_service.dart` | `scanLabel(foto)`: cek format JPG/PNG/WebP dan ukuran, kirim base64 |
| `lib/models/label_scan.dart` | Hasil pindai: nama, satuan, usulan jam, lama minum dari jumlah obat |
| `lib/screens/medication/label_scan_flow.dart` | Pilih kamera/galeri, dialog tunggu, pilih obat kalau lebih dari satu |
| `lib/widgets/scan_widgets.dart` | Kartu "Pindai etiket" dan bingkai kuning "periksa lagi" |
| `lib/screens/medication/medication_form_screen.dart` | Formulir terisi dari hasil pindai |

Alur: Jadwal Obat → Tambah obat → **Foto etiket**. Foto diperkecil di HP ke
1024 px. Hasilnya mengisi formulir dan tidak pernah langsung disimpan. Kolom
yang kurang jelas diberi bingkai kuning, yang hilang setelah kolomnya diubah.
Kalau masih ada kolom kuning saat Simpan, aplikasi meminta konfirmasi dulu.
Tanggal selesai yang dihitung dari jumlah obat selalu kuning. Dosis pecahan
seperti ½ tablet tidak dibulatkan: kolomnya kuning dan aturannya ditulis di
catatan.

### AI-2 di aplikasi

| File | Isi |
|---|---|
| `lib/models/voice_answer.dart` | `VoiceAnswer`, kata kunci di HP (`matchVoiceKeywords`) |
| `lib/services/speech_service.dart` | `SpeechInput`: pengenal suara bawaan HP lewat `speech_to_text`, bahasa Indonesia |
| `lib/services/ai_service.dart` | `understandVoice(teks, medicine:)` untuk kalimat yang tidak jelas |
| `lib/screens/dose/voice_answer_sheet.dart` | Lembar "Jawab dengan suara" dan `applyVoiceAction` |

Alur: tombol mikrofon di kartu **Obat berikutnya**, kartu besar **mode
lansia**, atau lembar detail dosis → pasien bicara → teks dicocokkan dulu
dengan kata kunci di HP ("sudah", "udah", "sampun", "nanti habis makan",
"lewati"). Hanya kalimat yang tidak cocok yang dikirim ke AI, jadi jawaban
sehari-hari tidak memakai kuota.

- Hasilnya selalu ditampilkan dulu ("Sudah minum", "Tunda", "Ada keluhan") dan
  baru dicatat setelah pasien menekan tombol. Tombol Sudah/Tunda/Lewati biasa
  selalu ada di bawahnya, jadi pasien tetap bisa menjawab saat AI gagal atau lambat.
- **Keluhan** ("pusing, jadi belum") disimpan ke catatan kesehatan (D7), lalu
  dosis ditunda (atau dicatat sudah diminum kalau pasien menyebut "sudah").
  Keluarga melihatnya di kartu **Keluhan terakhir**.
- **Tunda selalu 30 menit**, sama dengan tombol Tunda. `tunda_menit` dari AI
  sengaja tidak dipakai karena catat minum (D4) dan dashboard klinik menganggap
  dosis yang ditunda terlewat 1 jam setelah ditunda.
- Sebelum jam minumnya tiba, "nanti" tidak menunda apa pun, supaya pengingat
  jam aslinya tidak ikut terhapus.
- Kalau HP tidak punya pengenal suara atau izin mikrofon ditolak, pasien bisa
  mengetik jawabannya.
- Izin: `RECORD_AUDIO` dan query `RecognitionService` di `AndroidManifest.xml`,
  `NSMicrophoneUsageDescription` dan `NSSpeechRecognitionUsageDescription` di
  `Info.plist`.

### AI-2 lapor bebas di aplikasi

| File | Isi |
|---|---|
| `lib/models/voice_report.dart` | `VoiceReport` dan `buildReportItems`: mencocokkan obat dengan dosis di jadwal |
| `lib/services/ai_service.dart` | `understandReport(teks, scheduledMedicines:, now:)` |
| `lib/screens/dose/voice_report_sheet.dart` | Lembar "Lapor dengan suara", ringkasan, dan `applyVoiceReport` |

Alur: beranda pasien atau mode lansia → **Lapor dengan suara** → pasien
bercerita ("udah minum paramex, tensi tadi pagi jam 08.00 itu 132/80") →
ringkasan → **Simpan semua**, satu kali tekan. Lembar "Jawab dengan suara"
meneruskan kalimat yang menyebut angka tensi atau gula darah ke sini.

- **Obat di jadwal** menandai dosis yang jamnya paling cocok (D4, termasuk
  pengingat dan stok). Tanpa jam, dipilih dosis terakhir yang sudah tiba.
  Dosis yang sudah tercatat tidak dicatat dua kali.
- **Obat di luar jadwal** disimpan di catatan kesehatan (D7) berjenis keluhan
  dengan awalan "Minum obat di luar jadwal: ", jadi tidak butuh tabel baru dan
  langsung terlihat keluarga, klinik, dan laporan dokter. Aplikasi menyarankan
  bertanya ke apoteker; AI tidak menilai interaksi obat.
- **Tensi dan gula darah** memakai jam yang disebut. Angka dan jamnya bisa
  diubah lewat tombol pensil. Bingkai kuning muncul kalau angka tidak ada di
  kalimat, jam hanya perkiraan, nama obat tidak jelas, atau jumlahnya beda
  dari jadwal.
- **Rekaman tidak berhenti saat pasien diam sejenak.** Pengenal suara Android
  selalu memutus sendiri setelah jeda beberapa detik, jadi
  `ContinuousSpeechInput` menyambungnya lagi dan menggabungkan teksnya sampai
  pasien menekan **Selesai bicara**. Mikrofon baru mati sendiri setelah 2 menit
  tanpa kata baru. "Jawab dengan suara" tetap selesai sendiri setelah diam 4 detik.
- Laporan lebih dari 500 huruf tidak dipotong; pasien diminta meringkasnya.
- Kalau AI sibuk, "Coba lagi" mengirim kalimat yang sama tanpa bicara ulang.

### AI-3 di aplikasi

| File | Isi |
|---|---|
| `lib/models/weekly_summary.dart` | `WeekPeriod` (7 hari sampai kemarin), `WeeklyDigest` (angka seminggu), `WeeklySummary` |
| `lib/services/weekly_summary_service.dart` | Cari di HP/server, buat sekali lewat AI, simpan |
| `lib/services/weekly_summary_remote.dart` | Tabel `weekly_summaries` |
| `lib/screens/family/weekly_summary_sheet.dart` | Pita di beranda keluarga dan lembar ringkasan |
| `supabase/migrations/20261217000000_ringkasan_mingguan.sql` | Tabel dan RLS |
| `supabase/migrations/20261224000000_ringkasan_7_hari.sql` | Periode boleh mulai hari apa saja |

- Isinya **7 hari terakhir sampai kemarin** dan bergeser setiap hari, jadi
  paling banyak satu ringkasan per pasien per hari. Hari ini tidak ikut karena
  dosisnya belum lengkap. (Sebelum 24 Des 2026 periodenya Senin–Minggu.)
- Angka dihitung aplikasi dari dosis yang sudah selesai (diminum, dilewati,
  atau tidak dijawab). AI hanya menuliskannya. Kotak angka di lembar ringkasan
  selalu memakai hitungan aplikasi; peringatan `perlu_dicek` ditampilkan
  sebagai kotak **Periksa lagi**.
- Yang membuat: HP keluarga saat membuka beranda, atau HP pasien (yang punya
  keluarga tertaut) saat aplikasi dibuka. HP pasien punya data stok (D5) yang
  belum ada di server. Siapa pun yang lebih dulu menyimpan, ringkasan itu yang
  dibaca semua orang; tabel tidak bisa diubah setelah terisi.
- Sebelum menghitung, data terbaru diambil dulu dari server supaya ringkasan
  yang disimpan permanen tidak dihitung dari salinan lama.
- Kalau tidak ada dosis yang selesai di periode itu, AI tidak dipanggil. Kalau AI
  gagal, pita menampilkan pesan dan tombol **Coba lagi**; tidak dicoba ulang
  otomatis supaya kuota tidak habis.
- Nama pasien tidak dikirim: sapaan dipilih dari gelar di nama (Ibu, Bapak,
  Kakek, Nenek), selain itu "Pasien".

### AI-4 di aplikasi

| File | Isi |
|---|---|
| `lib/models/doctor_report.dart` | `ReportPeriod`, `DoctorReportData` (angka dari aplikasi), `DoctorReport`, `DoctorQuestion` |
| `lib/services/doctor_report_service.dart` | Cari di HP/server, buat lewat AI, perbarui, pertanyaan untuk dokter |
| `lib/services/doctor_report_remote.dart` | Tabel `doctor_reports` dan `doctor_questions` |
| `lib/services/doctor_report_pdf.dart` | PDF A4 (paket `pdf`) dan menu bagikan (paket `printing`) |
| `lib/screens/control/doctor_report_card.dart` | Kartu "Laporan untuk dokter" di halaman Jadwal kontrol |
| `lib/screens/control/doctor_report_page.dart` | Laporan di HP dan tombol Bagikan PDF |
| `supabase/migrations/20261221000000_laporan_dokter.sql` | Tabel dan RLS |

- **Mulai H-3** sebelum kontrol, HP pasien menyiapkan laporan saat aplikasi
  dibuka (`prepareDoctorReport` di `main.dart`). Keluarga memicunya saat
  membuka halaman Jadwal kontrol. Sebelum H-3 ada tombol **Siapkan sekarang**.
- **Periode**: sejak sehari setelah kontrol terakhir sampai hari laporan dibuat,
  paling lama 30 hari, karena catatan minum di HP hanya 35 hari terakhir.
- Angka kepatuhan, rata-rata, tertinggi, terendah, serta nilai awal dan akhir
  tensi atau gula darah dihitung aplikasi dan disimpan bersama laporan. AI hanya
  menulis kalimat kepatuhan, tren, daftar keluhan, dan pertanyaan.
- **Pertanyaan untuk dokter** bisa ditambahkan pasien dan keluarga kapan saja
  sebelum kontrol. Yang ditambahkan setelah laporan dibuat ditandai
  "Tambahan" dan tetap tercetak di PDF. **Perbarui dengan catatan terbaru**
  menyusun ulang laporan (memakai satu request AI).
- Laporan dibuat sekali per jadwal kontrol. Jika HP lain lebih dulu menyimpan,
  laporan itu yang dipakai.
- Jika AI gagal, ada tombol **Coba lagi** dan **Lihat tanpa AI**. Laporan tanpa
  AI memakai angka dan daftar yang sama, dengan kalimat sederhana dari data.
- PDF memuat nama pasien karena dibuat di HP untuk dokter. Nama pasien tidak
  pernah dikirim ke AI. Font bawaan PDF hanya memuat huruf Latin-1, jadi tanda
  baca lain dari AI diganti (`pdfSafe`).

### AI-5 di aplikasi

| File | Isi |
|---|---|
| `lib/models/medicine_answer.dart` | `MedicineAnswer`, `MedicineSummary`, dan contoh pertanyaan |
| `lib/services/ai_service.dart` | `summarizeMedicine(...)` dan `explainMedicine(pertanyaan, ...)` |
| `lib/screens/medication/medicine_question_sheet.dart` | Lembar "Ringkasan & tanya obat" |

- Dibuka dari menu **Tanya Obat** di beranda, tombol **Tanya soal obat** di
  mode lansia, dan **Ringkasan & tanya obat ini** di lembar detail dosis.
- **Keluarga** membukanya dari kartu **Ringkasan obat** di beranda, atau dengan
  mengetuk obat di halaman Jadwal obat. Untuk keluarga jawabannya tidak
  dibacakan otomatis.
- **Etiket tidak wajib.** Pilih obat dari jadwal atau ketik namanya, lalu
  **Lihat ringkasan** atau **Tanya sendiri**. Tanpa etiket, isinya informasi
  umum dari AI, diberi tanda, dan ada ajakan memotret etiket supaya lebih akurat.
- Kalau etiket atau brosur difoto (diperkecil seperti AI-1), isinya dipakai
  lebih dulu, dan foto yang sama dipakai untuk pertanyaan berikutnya. Bertanya
  bisa dengan suara, ketikan, atau contoh pertanyaan.
- Jawaban dibacakan (flutter_tts). Warna menunjukkan asalnya: hijau dari
  etiket, biru informasi umum, oranye "tanyakan ke apoteker".
  Pertanyaan soal minum beberapa obat bersamaan dijawab Edge Function tanpa AI.
- Setiap pertanyaan memakai satu request AI. Ringkasan tanpa etiket diingat
  selama aplikasi terbuka, jadi membuka obat yang sama lagi langsung tampil.

## Format permintaan dan hasil

Permintaan selalu `{"fitur": "...", "masukan": {...}}`. Berhasil:
`{"ok": true, "fitur", "model", "hasil": {...}}`. Gagal:
`{"ok": false, "galat": {"kode", "pesan"}}`.

**Jangan kirim nama pasien.** Masukan hanya berisi nama obat, angka, dan teks keluhan.

### AI-1 `pindai_etiket`

Masukan: `{"gambar": "<base64>", "tipe_gambar": "image/jpeg"}`. Perkecil foto
dulu ke sisi panjang ±1024 px (maksimal sekitar 3 MB).

Hasil:

```json
{
  "obat": [{
    "nama": "AMLODIPIN", "kekuatan": "5 mg", "dosis_per_minum": 1, "satuan": "tablet",
    "frekuensi_per_hari": 1, "waktu": ["pagi"], "aturan_makan": "sesudah", "jumlah": 30,
    "yakin": 0.95, "usulan_jam": ["07.00"], "kolom_perlu_dicek": []
  }],
  "perlu_dicek": [],
  "catatan": "(hanya kalau lebih dari satu obat) Tanyakan ke apoteker ..."
}
```

Kolom di `kolom_perlu_dicek` diberi tanda kuning di layar konfirmasi. Hasil
tidak pernah langsung jadi jadwal: pengguna wajib memeriksa dan menekan Simpan.

### AI-2 `lapor_suara`

Masukan: `{"teks": "belum, nanti habis makan", "obat": "Amlodipin 5 mg"}` (`obat` boleh kosong).
Cocokkan dulu jawaban sederhana ("sudah", "udah") di HP supaya tidak memakai kuota.

Hasil: `{"maksud": "tunda", "tunda_menit": 30, "keluhan": null}`. `maksud`
salah satu dari `sudah`, `tunda`, `lewati`, `keluhan`, `tidak_jelas`. Untuk
`tunda` dan `keluhan`, `tunda_menit` bawaannya 30.

### AI-2 `lapor_bebas`

Masukan (`teks` maksimal 500 karakter, `obat_jadwal` maksimal 30 nama):

```json
{
  "teks": "udah minum paramex sama amlodipin, tensi tadi pagi jam 08.00 itu 132/80",
  "sekarang": "14.30",
  "obat_jadwal": ["Amlodipin 5 mg", "Metformin 500 mg"]
}
```

Hasil:

```json
{
  "obat": [{"nama": "paramex", "nama_jadwal": null, "jumlah": null, "satuan": null,
            "hari_lalu": 0, "jam": null, "jam_perkiraan": false, "waktu": null, "perlu_dicek": false}],
  "tensi": [{"atas": 132, "bawah": 80, "hari_lalu": 0, "jam": "08.00",
             "jam_perkiraan": false, "waktu": "pagi", "perlu_dicek": false}],
  "gula": [],
  "keluhan": null,
  "tidak_dicatat": []
}
```

`gula` berisi `nilai` dan `keterangan` (`puasa`, `sesudah makan`, `sewaktu`,
atau null). Kode memeriksa jawaban AI: `nama_jadwal` harus ada di
`obat_jadwal`, angka di luar batas wajar dipindah ke `tidak_dicatat`, dan
angka atau nama obat yang tidak ada di kalimat diberi `perlu_dicek: true`.
"Tadi pagi" tanpa jam menjadi 07.00 dengan `jam_perkiraan: true`.

### AI-3 `ringkasan_mingguan`

Angka dihitung aplikasi, AI hanya menuliskannya. `sapaan` salah satu dari
`Ibu`, `Bapak`, `Kakek`, `Nenek`, `Pasien`. `dibuat` (boleh kosong) adalah hari
ringkasan dibuat, dipakai untuk menghitung "kontrol ... hari lagi".

```json
{
  "sapaan": "Ibu",
  "periode": {"mulai": "2026-12-07", "selesai": "2026-12-13"},
  "dibuat": "2026-12-14",
  "dosis": {"diminum": 18, "total": 21, "terlewat": 3, "ditunda": 2},
  "obat": [{"nama": "Metformin 500 mg", "diminum": 11, "total": 14, "terlewat_pada": ["Sabtu malam"]}],
  "stok": [{"nama": "Amlodipin 5 mg", "sisa_hari": 4}],
  "keluhan": [{"tanggal": "2026-12-10", "isi": "pusing pagi hari"}],
  "kontrol_berikutnya": "2026-12-20"
}
```

Hasil: `{"ringkasan", "saran": [...], "angka": {..., "persen_diminum"}, "perlu_dicek": [...]}`.
Simpan hasilnya di Supabase; jangan dibuat ulang setiap kali dibuka.

### AI-4 `laporan_dokter`

```json
{
  "periode": {"mulai": "2026-11-15", "selesai": "2026-12-13"},
  "kepatuhan": {"diminum": 80, "total": 87},
  "obat": [{"nama": "Amlodipin 5 mg", "aturan": "1x sehari pagi sesudah makan"}],
  "tensi": [{"tanggal": "2026-12-13", "sistolik": 140, "diastolik": 90}],
  "gula_darah": [{"tanggal": "2026-12-13", "nilai": 130}],
  "keluhan": [{"tanggal": "2026-12-10", "isi": "pusing pagi hari"}],
  "pertanyaan": ["apakah pusing pagi ada hubungannya dengan obat"]
}
```

Hasil: `{"kepatuhan", "tren", "keluhan": [...], "pertanyaan_untuk_dokter": [...], "angka", "perlu_dicek"}`.
`angka` berisi persen kepatuhan, rata-rata, nilai awal, akhir, tertinggi, dan
terendah yang dihitung kode. Pakai angka ini untuk tabel di PDF.

### AI-5 `penjelasan_obat`

Masukan: `{"pertanyaan": "Obat ini untuk apa?", "obat": "Amlodipin 5 mg"}`.
Boleh ditambah atau diganti `teks_etiket`, atau `gambar` + `tipe_gambar` berisi
foto etiket/brosur. Minimal salah satu dari `obat` atau etiket harus ada.

Hasil: `{"jawaban": "...", "tercantum": true, "sumber": "etiket"}`. `sumber`:
`etiket`, `umum` (pengetahuan umum AI), atau `apoteker` (AI tidak tahu, atau
pertanyaannya soal minum beberapa obat bersamaan; jawabannya kalimat tetap).

### AI-5 `ringkasan_obat`

Masukan: `obat` dan/atau etiket, sama seperti di atas.

Hasil: `{"dikenal": true, "nama", "kegunaan", "cara_minum", "efek_samping": [...],
"perhatian": [...], "dari_etiket": ["cara_minum"]}`. Kolom yang tidak ada di
`dari_etiket` adalah informasi umum. `dikenal: false` berarti AI tidak yakin
obat apa itu, dan kolom lainnya kosong.

### Kode galat

| HTTP | `kode` | Arti |
|---|---|---|
| 400 | `MASUKAN_TIDAK_VALID` | Masukan salah; `pesan` menyebut kolomnya |
| 401 | `TIDAK_MASUK` | Belum login atau sesi habis |
| 422 | `AI_DIBLOKIR` | Ditolak filter keamanan Google |
| 429 | `KUOTA_HABIS` | Kuota harian semua model habis |
| 500 | `KONFIGURASI` | Secret `GEMINI_API_KEY` belum diisi |
| 502 | `JAWABAN_TIDAK_VALID`, `AI_GAGAL` | Jawaban AI rusak, atau galat lain |
| 503 | `AI_SIBUK` | Semua model sedang ramai; coba lagi beberapa saat |
| 504 | `WAKTU_HABIS` | AI terlalu lama menjawab |

## Aturan keamanan yang dijaga kode

- Kalimat AI yang menyarankan mengubah dosis atau menghentikan obat diganti
  dengan "Untuk mengubah dosis atau menghentikan obat, tanyakan dulu ke dokter."
- Angka di ringkasan dan laporan yang tidak ada di data masuk `perlu_dicek`.
- AI-5 boleh memakai pengetahuan umum kalau etiketnya tidak ada, tetapi angka
  dosis tidak pernah berasal dari situ: kalimatnya diganti "Jumlah dan jam
  minumnya ikuti etiket atau anjuran dokter." Interaksi obat tidak pernah
  dinilai AI.
- Sapaan dibatasi daftar tetap supaya nama pasien tidak terkirim.

## Menguji

Tes tanpa internet (Gemini dan Supabase Auth dipalsukan), butuh Node 22.18+ atau 24:

```
node --test supabase/functions/tests/ai.test.ts
```

Mencoba langsung ke Google dengan data dummy, memakai kunci di `.env` (memakai kuota):

```
node supabase/functions/tests/coba_langsung.ts lapor_suara "belum, nanti habis makan"
node supabase/functions/tests/coba_langsung.ts lapor_bebas "udah minum paramex, tensi tadi pagi jam 08.00 itu 132/80"
node supabase/functions/tests/coba_langsung.ts pindai_etiket path/ke/foto_etiket.jpg
node supabase/functions/tests/coba_langsung.ts ringkasan_mingguan
node supabase/functions/tests/coba_langsung.ts laporan_dokter
node supabase/functions/tests/coba_langsung.ts penjelasan_obat "Obat ini untuk apa?"
node supabase/functions/tests/coba_langsung.ts ringkasan_obat "Metformin 500 mg"
```
