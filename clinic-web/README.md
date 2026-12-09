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

1. Salin `.env.example` menjadi `.env.local`, lalu isi URL dan publishable key
   Supabase. Nilainya sama dengan `SUPABASE_URL` dan
   `SUPABASE_PUBLISHABLE_KEY` di `.env` aplikasi HP.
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
| `npm test` | Unit test (Vitest): aturan login, ringkasan beranda, format tanggal |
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
      pasien/ kontrol/ laporan/   placeholder
      pasien/[id]/        detail pasien (placeholder K4)
  components/             tampilan: menu, beranda, placeholder
  lib/
    auth/                 aturan login klinik dan pesan untuk pengguna
    clinic/               tipe data, query Supabase, ringkasan beranda
    supabase/             klien Supabase untuk browser dan server
test/                     unit test (Vitest)
```

## Status fitur

| Kode | Fitur | Status |
| --- | --- | --- |
| K1 | Login email dan kata sandi, khusus akun klinik | Selesai |
| – | Kerangka menu (desktop, tablet, HP) | Selesai |
| – | Beranda: jumlah pasien, kontrol minggu ini, catatan 7 hari, angka di luar batas, agenda kontrol (data langsung dari Supabase Realtime) | Selesai |
| K2, K6 | Daftar pasien, tambah pasien dengan kode undangan | Placeholder (Tahap 2) |
| K3 | Daftar "Perlu ditindaklanjuti" | Placeholder (aturan sudah ditampilkan) |
| K4 | Detail pasien | Placeholder (Tahap 3, tab sudah ada) |
| K5 | Jadwal kontrol dari klinik | Placeholder (Tahap 4) |
| K8–K10 | Laporan CSV, stok obat, ringkasan AI | Placeholder (Tahap 6) |
