# Setup Supabase

## Sekali saja (pemilik proyek Supabase)

1. Di SQL Editor, jalankan berurutan:
   1. `supabase/migrations/20261209000000_skema_awal.sql`
   2. `supabase/migrations/20261210000000_realtime_tautan.sql`
   3. `supabase/migrations/20261211000000_realtime_jadwal_obat.sql`
   4. `supabase/migrations/20261212000000_lindungi_jawaban_minum.sql`
   5. `supabase/migrations/20261213000000_nama_klinik_untuk_keluarga.sql`
   6. `supabase/migrations/20261217000000_ringkasan_mingguan.sql` (AI-3)
   7. `supabase/migrations/20261221000000_laporan_dokter.sql` (AI-4)
   8. `supabase/migrations/20261224000000_ringkasan_7_hari.sql` (AI-3, periode bebas)
   9. `supabase/seed_demo.sql` (akun demo, jadwal obat, riwayat minum 7 hari,
      catatan kesehatan, jadwal kontrol;
      kata sandi `demo123`). Termasuk `dewi@demo.com` (kode `DEWI24`), pasien
      yang sengaja belum tertaut ke klinik untuk mencoba **Tambah pasien**.
      Aman dijalankan ulang setiap ada data demo baru.

   Sebelum demo, jalankan `supabase/demo_riwayat_siti.sql` untuk mengisi hari
   kosong di riwayat Ibu Siti (14 hari terakhir), sebelum aplikasi dibuka.
2. Authentication → Sign In / Providers → Email: matikan **Confirm email**.
3. Bagikan **Project URL** dan **publishable key** (Project Settings → API) ke anggota tim.
   Jangan bagikan atau memakai secret / service_role key di aplikasi.

## Setiap anggota tim

1. Salin `.env.example` menjadi `.env` (tidak masuk Git), isi URL dan key.
2. Jalankan aplikasi dengan:

   ```
   flutter run --dart-define-from-file=.env
   ```

   Di VS Code / Android Studio, tambahkan `--dart-define-from-file=.env`
   ke argumen run. Tanpa ini aplikasi menampilkan "Supabase belum diatur".
3. Jika HP pernah memakai versi lama aplikasi, hapus data aplikasi dulu
   (Setelan → Aplikasi → RawatBareng → Hapus data) supaya data contoh lama
   dengan ID `'siti'` diganti data contoh baru.

## Dashboard web klinik

Dashboard klinik dibuat dengan Next.js di folder `clinic-web/` dan memakai
proyek Supabase yang sama. Salin `clinic-web/.env.example` menjadi
`clinic-web/.env.local`, lalu isi dengan URL dan publishable key yang sama
dengan `.env` aplikasi HP. Cara menjalankan dan deploy ke Vercel ada di
`clinic-web/README.md`.

Hanya akun berperan `klinik` yang terdaftar di `clinic_members` yang bisa
masuk; akun pasien dan keluarga ditolak dan diarahkan ke aplikasi HP. Akun
demo: `klinik@demo.com` / `demo123` (Klinik Sehat Bersama).

Klinik menambah pasien dengan kode undangan pasien (sama dengan kode untuk
keluarga). Pasien menyetujui, menolak, atau mencabut akses klinik di HP: tab
**Keluarga → Klinik saya** (`ClinicLinkService`, tabel `clinic_patients`).

## Fitur AI

Semua fitur AI lewat Edge Function `ai` (Gemma 4). Cara memasang secrets,
deploy, dan memanggilnya dari Flutter ada di `docs/edge_function_ai.md`.

AI-3 Ringkasan 7 hari terakhir butuh tabel `weekly_summaries`
(`20261217000000_ringkasan_mingguan.sql`, lalu
`20261224000000_ringkasan_7_hari.sql`). Tanpa keduanya ringkasan tetap
dibuat, tetapi hanya tersimpan di HP yang membuatnya.

AI-4 Laporan untuk dokter butuh tabel `doctor_reports` dan `doctor_questions`
(`20261221000000_laporan_dokter.sql`). Tanpa tabel itu laporan tetap dibuat
di HP, tetapi pertanyaan untuk dokter tidak bisa disimpan.

## Status pemindahan ke Supabase

| Fitur | Status |
|---|---|
| D1 Akun & penautan keluarga | Supabase (`AccountService`) |
| D2 Jadwal obat | Supabase (`MedicationScheduleService`), salinan di HP untuk offline |
| D4 Catat minum | Supabase (`DoseLogService`), antrean kirim saat offline |
| D5 Stok | masih di HP |
| D6 Jadwal kontrol | Supabase (`ControlService`), pola D2; klinik juga bisa membuat jadwal |
| D7 Catatan kesehatan | Supabase (`HealthRecordService`), antrean kirim saat offline |
| D3 Pengingat, D8 Mode lansia | tetap di HP (khusus perangkat) |
| AI-3 Ringkasan mingguan | Supabase (`WeeklySummaryService`), dibuat sekali per pasien per hari |
| AI-4 Laporan untuk dokter | Supabase (`DoctorReportService`), satu laporan per jadwal kontrol, beserta pertanyaan |

Saat memindahkan sebuah service:

- Nama kolom di database pakai `snake_case` (`patient_id`), jadi tambahkan
  `fromRow` / `toRow` di model.
- Waktu dikirim `waktu.toUtc().toIso8601String()` dan dibaca
  `DateTime.parse(teks).toLocal()`. Kolom tanggal saja (`start_date`) dikirim `yyyy-mm-dd`.
- ID pasien adalah UUID Supabase (`accounts.currentUser!.id`). ID akun demo ada
  di `lib/data/demo_ids.dart`.
- Aturan akses sudah diatur RLS di database: pasien baca-tulis, keluarga dan
  klinik hanya baca (klinik boleh menulis jadwal kontrol).

Contoh yang sudah jadi: D2 (`medication_schedule_service.dart` +
`medication_schedule_remote.dart`). Polanya: service tetap memegang data di
memori dan salinan di HP; `useAccount()` dipanggil `main.dart` saat akun
berganti; simpan/hapus ke server dulu, baru ke HP. Tanpa `remote` (unit
test), service bekerja seperti dulu dengan data demo lokal.

D4 (`dose_log_service.dart` + `dose_log_remote.dart`) memakai pola berbeda
karena pasien harus bisa mencatat walau offline: jawaban disimpan di HP dulu,
masuk antrean, lalu dikirim di latar belakang. Antrean dikirim ulang saat
aplikasi dibuka kembali atau saat ada catatan baru. Pakai pola ini untuk data
yang ditulis pasien sehari-hari (D7), dan pola D2 untuk data yang jarang diubah.
