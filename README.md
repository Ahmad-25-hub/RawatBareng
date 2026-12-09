# RawatBareng

Aplikasi Flutter pengingat obat dan kontrol pasien kronis.

## Fitur Utama

- Pengingat jadwal minum obat
- Pengingat jadwal kontrol rutin pasien

## Cara Menjalankan

```bash
flutter pub get
flutter run --dart-define-from-file=.env
```

Dashboard web untuk klinik ada di folder `clinic-web/` (Next.js). Hanya akun
berperan klinik yang bisa masuk, misalnya `klinik@demo.com`:

```bash
cd clinic-web
npm install
npm run dev
```

Panduan lengkap, termasuk deploy ke Vercel, ada di `clinic-web/README.md`.

Lihat `docs/supabase_setup.md` untuk menyiapkan `.env` dan akun demo.
