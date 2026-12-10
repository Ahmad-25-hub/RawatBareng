# RawatBareng Klinik (dashboard web)

Dashboard untuk petugas klinik: memantau pasien kronis yang memakai aplikasi
RawatBareng di HP. Dibuat dengan Next.js dan memakai proyek Supabase yang sama
dengan aplikasi HP.

Hanya akun berperan `klinik` yang terdaftar di sebuah klinik (`clinic_members`)
yang bisa masuk. Akun pasien dan keluarga ditolak, sesinya langsung diakhiri,
lalu diarahkan ke aplikasi HP. Batas data tetap dijaga RLS di database: klinik
hanya melihat pasien yang sudah memberi izin.

## Menjalankan di komputer

Butuh Node.js 20.9 atau lebih baru.

1. Isi URL dan publishable key Supabase. Ada dua cara, pilih salah satu:
   - Isi `RawatBareng/.env` (file yang sama dengan aplikasi HP) dengan
     `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY`. `next.config.ts` memetakan
     keduanya menjadi `NEXT_PUBLIC_*` saat dev/build.
   - Atau salin `clinic-web/.env.example` menjadi `clinic-web/.env.local` dan
     isi `NEXT_PUBLIC_SUPABASE_URL` serta
     `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`.
2. Jalankan:

   ```bash
   npm install
   npm run dev
   ```

3. Buka <http://localhost:3000>, lalu masuk dengan akun demo
   `klinik@demo.com` / `demo123` (tombol **Isi otomatis** di layar masuk).

Perintah lain:

| Perintah | Kegunaan |
| --- | --- |
| `npm test` | Unit test (Vitest): aturan login, ringkasan beranda, format tanggal, kepatuhan obat, agenda kontrol |
| `npm run lint` | Pemeriksaan ESLint |
| `npm run typecheck` | Pemeriksaan TypeScript |
| `npm run build` | Build produksi, sama dengan yang dijalankan Vercel |

## Deploy ke Vercel

Folder ini berada di dalam repo aplikasi Flutter, jadi Vercel diarahkan ke
subfolder ini saja.

1. Di Vercel: **Add New → Project**, lalu import repo GitHub RawatBareng.
2. **Root Directory**: pilih `clinic-web`. Framework otomatis terdeteksi
   sebagai Next.js; perintah build dan install tidak perlu diubah.
3. **Environment Variables**: isi `NEXT_PUBLIC_SUPABASE_URL` dan
   `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Jangan pernah mengisi kunci
   `service_role`: semua variabel `NEXT_PUBLIC_` ikut terkirim ke browser.
4. Deploy. Setelah itu, setiap push ke GitHub otomatis di-deploy ulang.
5. Opsional: di **Settings → Build and Deployment**, aktifkan
   **Skip deployments when there are no changes to the root directory or its
   dependencies**, supaya commit yang hanya mengubah kode Flutter tidak
   memicu build web.

Jika memakai Supabase Auth dengan email konfirmasi atau reset kata sandi,
tambahkan alamat Vercel (misalnya `https://rawatbareng-klinik.vercel.app`) di
Supabase → Authentication → URL Configuration.

## Isi folder

```
src/
  proxy.ts                memperbarui sesi Supabase, mengarahkan yang belum masuk ke /masuk
  app/
    masuk/                layar masuk (K1) dan Server Action login
    keluar/route.ts       keluar, lalu kembali ke /masuk
    (dasbor)/             halaman yang butuh akun klinik
      layout.tsx          memeriksa peran klinik di server
      page.tsx            beranda
      pasien/             daftar pasien (versi minimum) dan detail pasien (K4)
      jadwal-kontrol/     agenda dan formulir jadwal kontrol (K5) + Server Action
      kontrol/            alamat lama, diteruskan ke /jadwal-kontrol
      laporan/            placeholder
  components/
    pasien/               daftar pasien, tab detail, grafik tensi dan gula darah
    jadwal/               formulir jadwal kontrol
    shell/ overview/      kerangka dashboard dan beranda
  lib/
    auth/                 aturan login klinik dan pesan untuk pengguna
    clinic/               tipe data, query Supabase, kepatuhan, agenda, peringatan
    supabase/             klien Supabase untuk browser dan server
    constants.ts          ambang peringatan (sama dengan aplikasi HP)
    time.ts               kalender dan jam Asia/Jakarta
    env.ts                pembacaan NEXT_PUBLIC_* → SUPABASE_*
test/                     unit test (Vitest)
```

## Status fitur

| Kode | Fitur | Status |
| --- | --- | --- |
| K1 | Login email dan kata sandi, khusus akun klinik | Selesai |
| – | Kerangka menu (desktop, tablet, HP) | Selesai |
| – | Beranda: jumlah pasien, kontrol minggu ini, catatan 7 hari, angka di luar batas, agenda kontrol (data langsung dari Supabase Realtime) | Selesai |
| K2, K6 | Daftar pasien, tambah pasien dengan kode undangan | Daftar versi minimum (pencarian + tautan detail). Tabel lengkap K2/K6 menyusul |
| K3 | Daftar "Perlu ditindaklanjuti" | Placeholder (aturan sudah ditampilkan) |
| K4 | Detail pasien: ringkasan, obat & kepatuhan, catatan kesehatan, kontrol | Selesai |
| K5 | Jadwal kontrol: agenda mingguan, buat, ubah, hapus | Selesai |
| K8–K10 | Laporan CSV, stok obat, ringkasan AI | Placeholder (Tahap 6) |
