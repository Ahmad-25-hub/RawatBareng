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

Untuk mencoba **Tambah pasien**, pakai kode `DEWI24` (Ibu Dewi Lestari, belum
tertaut ke klinik). Pasien lalu menyetujui di aplikasi HP: masuk sebagai
`dewi@demo.com` / `demo123`, tab **Keluarga → Klinik saya → Setujui**.

Perintah lain:

| Perintah | Kegunaan |
| --- | --- |
| `npm test` | Unit test (Vitest): aturan login, ringkasan beranda, format tanggal, kepatuhan obat, agenda kontrol, daftar dan peringatan pasien, tambah dan lepas pasien |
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
      pasien/             daftar pasien (K2), tambah dan lepas pasien (K6)
      pasien/[id]/        detail pasien (K4)
      jadwal-kontrol/     agenda dan formulir jadwal kontrol (K5) + Server Action
      kontrol/            alamat lama, diteruskan ke /jadwal-kontrol
      laporan/            placeholder
  components/
    patients/             daftar pasien, "Perlu ditindaklanjuti" (K3), dialog tambah/lepas
    pasien/               tab detail pasien, grafik tensi dan gula darah
    jadwal/               formulir jadwal kontrol
    shell/ overview/      kerangka dashboard dan beranda
  lib/
    auth/                 aturan login klinik dan pesan untuk pengguna
    constants.ts          ambang tensi, gula darah, kepatuhan (sama dengan aplikasi HP)
    time.ts               kalender dan jam WIB
    clinic/               tipe data, query Supabase, ringkasan beranda
      adherence.ts        dosis, status terlewat, dan kepatuhan (sama dengan aplikasi HP)
      warnings.ts         peringatan di detail pasien (K4)
      alerts.ts           peringatan "Perlu ditindaklanjuti" (K3), memakai aturan yang sama
      agenda.ts           agenda kontrol (K5), status jadwal per hari
      patient-list.ts     baris tabel pasien, filter, dan urutan (K2)
      patient-links.ts    kode undangan, tambah dan lepas pasien (K6)
      realtime.ts         langganan Supabase Realtime untuk pembaruan langsung (K7)
    supabase/             klien Supabase untuk browser dan server
    constants.ts          ambang peringatan (sama dengan aplikasi HP)
    time.ts               kalender dan jam Asia/Jakarta
    env.ts                pembacaan NEXT_PUBLIC_* → SUPABASE_*
test/                     unit test (Vitest)
```

## Aturan peringatan (K3 dan K4)

Daftar "Perlu ditindaklanjuti" (`src/lib/clinic/alerts.ts`) dan peringatan di
detail pasien (`src/lib/clinic/warnings.ts`) memakai perhitungan yang sama
(`adherence.ts`, `agenda.ts`) dan ambang di `src/lib/constants.ts`, yang sama
dengan aplikasi HP. Semua tanggal memakai kalender WIB.

| Peringatan | Muncul jika | Bobot |
| --- | --- | --- |
| Tensi tinggi/rendah | tensi terakhir (7 hari) ≥ 140/90 atau < 90/60 | 4 |
| Gula darah tinggi/rendah | gula darah terakhir (7 hari) ≥ 200 atau < 70 | 4 |
| Dosis terlewat | ada dosis hari ini yang terlewat, atau 2 dosis berturut-turut terlewat | 3 |
| Keluhan baru | ada keluhan dalam 3 hari terakhir | 2 |
| Kepatuhan rendah | kepatuhan 7 hari di bawah 80% | 2 |
| Kontrol belum dikonfirmasi | tanggal kontrol sudah lewat (sampai 30 hari) tapi belum ditandai selesai; pada hari kontrol itu sendiri belum dianggap lewat | 1 |

Dosis dianggap terlewat jika tidak dijawab sampai 1 jam setelah jamnya (atau
1 jam setelah ditunda). Bobot hanya dipakai untuk mengurutkan: pasien dengan
peringatan terberat di atas, lalu jumlah bobot, lalu nama.

## Status fitur

| Kode | Fitur | Status |
| --- | --- | --- |
| K1 | Login email dan kata sandi, khusus akun klinik | Selesai |
| – | Kerangka menu (desktop, tablet, HP) | Selesai |
| – | Beranda: jumlah pasien, kontrol minggu ini, catatan 7 hari, angka di luar batas, agenda kontrol (data langsung dari Supabase Realtime) | Selesai |
| K2 | Daftar pasien: kepatuhan 7 hari, dosis terlewat hari ini, tensi terakhir, kontrol berikutnya, peringatan; bisa dicari, difilter, dan diurutkan | Selesai |
| K3 | Daftar "Perlu ditindaklanjuti" di beranda, paling mendesak di atas | Selesai |
| K4 | Detail pasien: ringkasan, obat & kepatuhan, catatan kesehatan, kontrol | Selesai |
| K5 | Jadwal kontrol: agenda mingguan, buat, ubah, hapus | Selesai |
| K6 | Tambah pasien dengan kode undangan, status menunggu/disetujui, lepas tautan (pasien menyetujui di HP: **Klinik saya**) | Selesai |
| K7 | Pembaruan langsung (Supabase Realtime) di beranda, daftar pasien, detail pasien, dan jadwal kontrol | Selesai |
| K8–K10 | Laporan CSV, stok obat, ringkasan AI | Placeholder (Tahap 6) |
