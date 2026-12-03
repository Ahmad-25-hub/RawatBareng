# Panduan Developer: Catat Minum (D4)

Pekerjaan **Fauzan** untuk fitur **D4**: tombol besar **Sudah / Tunda / Lewati**,
tercatat dengan waktu. D4 tidak memakai AI, backend baru, atau paket baru.

## 1. Aturan

| Aksi | Dicatat | Pengingat (D3) | Stok (D5) |
|---|---|---|---|
| Sudah minum | `sudah` + waktu | dibatalkan | berkurang sebanyak dosis, satu kali |
| Tunda | `ditunda` + waktu tunda | pengingat baru +30 menit | tetap |
| Lewati | `dilewati` + waktu | dibatalkan | tetap |
| Tidak dijawab | `terlewat` | dibatalkan | tetap |

- **Terlewat**: 60 menit setelah jam minum (atau setelah waktu tunda) tanpa
  jawaban. Diperiksa saat aplikasi dibuka, saat kembali ke depan, saat jadwal
  berubah, dan tiap menit selama aplikasi terbuka.
- Tunda dan Lewati baru aktif setelah jam minum tiba. Tunda maksimal 3 kali.
- Dosis `ditunda`, `dilewati`, atau `terlewat` boleh dikoreksi menjadi `sudah`.
  Dosis `sudah` tidak bisa dibatalkan.
- Jam yang sudah lewat sebelum jadwal dibuat/diubah tidak dianggap terlewat.
- Kepatuhan = sudah ÷ (sudah + dilewati + terlewat), 7 hari terakhir.

Batas 60 menit dan 3 kali tunda adalah keputusan implementasi (konsep tidak
menyebut angkanya). Ubah lewat `answerWindow` dan `maxPostpones`.

## 2. File

Baru:

| File | Isi |
|---|---|
| `lib/models/dose_record.dart` | `DoseStatus`, `DoseSource`, `DoseRecord`, `AdherenceSummary` |
| `lib/services/dose_log_service.dart` | Service D4 (global `doseLogs`) |
| `lib/widgets/dose_widgets.dart` | Tombol besar, lembar aksi, pesan hasil |
| `lib/screens/dose/dose_history_page.dart` | Riwayat minum |
| `test/dose_log_service_test.dart`, `test/dose_widget_test.dart` | Test D4 |

Diubah: `main.dart`, `data/sample_data.dart`, `widgets/health_widgets.dart`,
`screens/patient/patient_home_page.dart`, `screens/family/family_home_page.dart`.
File service D2, D3, dan D5 tidak diubah.

## 3. Integrasi untuk fitur lain

```dart
// AI-2 (lapor suara) memakai jalur yang sama dengan tombol.
await doseLogs.markTaken(dose, source: DoseSource.suara);
await doseLogs.postpone(dose, delay: const Duration(minutes: 30),
    source: DoseSource.suara, note: 'Nanti habis makan');

// Notifikasi keluarga: sweep() mengembalikan dosis yang baru terlewat.
final missed = await doseLogs.sweep();

// AI-3 / AI-4: angka dihitung kode.
final summary = doseLogs.adherenceOf(patientId, days: 7);
```

## 4. Keterbatasan

- Data hanya tersimpan di HP (`shared_preferences`, key `dose_log_v1`). Mode
  keluarga hanya melihatnya di perangkat yang sama.
- Belum ada notifikasi ke HP keluarga (butuh Supabase + FCM).
- Saat aplikasi tertutup, status `terlewat` baru dicatat ketika dibuka lagi.
- Tombol belum ada langsung di notifikasi; pasien membuka aplikasi dulu.
- Setelah ditunda, D3 hanya memasang satu pengingat (tanpa pengingat kedua).
- Ringkasan AI di beranda keluarga masih teks contoh (AI-3).
