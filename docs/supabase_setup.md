# Setup Supabase

## Sekali saja (pemilik proyek Supabase)

1. Di SQL Editor, jalankan berurutan:
   1. `supabase/migrations/20261209000000_skema_awal.sql`
   2. `supabase/migrations/20261210000000_realtime_tautan.sql`
   3. `supabase/seed_demo.sql` (akun demo, kata sandi `demo123`)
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

## Status pemindahan ke Supabase

| Fitur | Status |
|---|---|
| D1 Akun & penautan keluarga | Supabase (`AccountService`) |
| D2 Jadwal obat | masih di HP |
| D4 Catat minum | masih di HP |
| D5 Stok | masih di HP |
| D6 Jadwal kontrol | masih di HP |
| D7 Catatan kesehatan | masih di HP |
| D3 Pengingat, D8 Mode lansia | tetap di HP (khusus perangkat) |

Saat memindahkan sebuah service:

- Nama kolom di database pakai `snake_case` (`patient_id`), jadi tambahkan
  `fromRow` / `toRow` di model.
- Waktu dikirim `waktu.toUtc().toIso8601String()` dan dibaca
  `DateTime.parse(teks).toLocal()`. Kolom tanggal saja (`start_date`) dikirim `yyyy-mm-dd`.
- ID pasien adalah UUID Supabase (`accounts.currentUser!.id`). ID akun demo ada
  di `lib/data/demo_ids.dart`.
- Aturan akses sudah diatur RLS di database: pasien baca-tulis, keluarga dan
  klinik hanya baca (klinik boleh menulis jadwal kontrol).
