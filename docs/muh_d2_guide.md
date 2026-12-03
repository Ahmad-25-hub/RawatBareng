# Panduan Developer: Jadwal Obat (D2)

Dokumen ini menjelaskan pekerjaan **Muh** untuk fitur **D2 (Jadwal obat)**:
nama obat, dosis, jam minum, sebelum/sesudah makan, serta tanggal mulai dan
selesai. D2 adalah sumber data untuk pengingat (D3), stok (D5), dan nanti catat
minum (D4).

Seperti fitur dasar lain, D2 tidak memakai AI atau backend. Data disimpan di HP
memakai `shared_preferences`.

---

## 1. Yang bisa dilakukan

**Pasien**

- Menu **Jadwal Obat** di beranda → daftar obat yang sedang diminum, akan
  dimulai, dan sudah selesai.
- **Tambah obat**: nama, kekuatan (mis. 5 mg), jumlah sekali minum + satuan,
  jam minum (pilihan cepat 1x/2x/3x sehari, bisa diubah atau ditambah), aturan
  makan (sebelum/saat/sesudah makan/kapan saja), tanggal mulai dan selesai
  (pilihan cepat 7 hari, 1 bulan, 3 bulan), catatan, dan **jumlah obat yang
  dimiliki** (langsung masuk ke stok D5, sesuai alur di konsep).
- Ketuk kartu obat untuk **mengubah** atau **menghapus** jadwal. Menghapus
  jadwal menghentikan pengingatnya, tetapi data stok tidak ikut terhapus.
- Beranda: kartu "Obat berikutnya", progres, dan "Jadwal hari ini" sekarang
  dihitung dari jadwal asli.

**Keluarga**

- Beranda keluarga → bagian "Obat hari ini" memakai jadwal asli; tautan
  **Jadwal obat** membuka daftar jadwal pasien dalam mode **hanya lihat**.

---

## 2. Struktur file

| File | Kegunaan |
|---|---|
| `lib/models/medication_schedule.dart` | Model jadwal (milik bersama D2/D3/D5). D2 menambah `note`, `MealTiming`, `ScheduledDose`, `copyWith`, dan label tampilan. |
| `lib/services/medication_schedule_service.dart` | Service D2: simpan, ubah, hapus, validasi, dosis per hari, ID obat. Global `medicationSchedules`. |
| `lib/services/medication_schedule_source.dart` | Kontrak baca-saja untuk D3/D5 (adapter demo lama dihapus). |
| `lib/screens/medication/medication_schedule_page.dart` | Halaman daftar jadwal (pasien & keluarga). |
| `lib/screens/medication/medication_form_screen.dart` | Formulir tambah/ubah/hapus jadwal. |
| `lib/widgets/medication_widgets.dart` | Kartu jadwal, chip jam, warna obat, status jadwal. |
| `test/medication_schedule_service_test.dart` | Unit test D2. |
| `test/medication_schedule_widget_test.dart` | Widget test halaman dan formulir D2. |

File lain yang disentuh: `main.dart` (inisialisasi + penghubung D2→D3/D5),
`data/sample_data.dart` (`Dose` sekarang membungkus jadwal asli),
`widgets/health_widgets.dart` (`TodayDosesCard`), beranda pasien dan keluarga,
`utils.dart` (`formatShortDate`).

---

## 3. API service

```dart
await medicationSchedules.init();

// Membaca
medicationSchedules.schedulesFor('siti');          // semua jadwal pasien
medicationSchedules.activeOf('siti');              // sedang diminum hari ini
medicationSchedules.upcomingOf('siti');            // belum mulai
medicationSchedules.finishedOf('siti');            // sudah selesai
medicationSchedules.dosesOn('siti', DateTime.now()); // jam minum hari ini

// Menyimpan (tambah atau ganti berdasarkan id). Mengembalikan pesan error
// atau null jika berhasil.
final error = await medicationSchedules.save(schedule);

// Menghapus
await medicationSchedules.delete(schedule.id);

// Validasi tanpa menyimpan
MedicationScheduleService.validate(schedule);
```

Aturan validasi: nama obat wajib, jumlah sekali minum ≥ 1, satuan wajib,
minimal satu jam minum, tidak boleh ada jam yang sama, dan tanggal selesai tidak
boleh sebelum tanggal mulai.

### ID obat (penghubung ke stok D5)

`resolveMedicineId(...)` membuat ID yang stabil:

1. Obat dengan **nama + kekuatan sama** (huruf besar/kecil dan spasi diabaikan)
   memakai ID yang sudah ada, baik dari jadwal lain maupun dari data stok. Jadi
   jika jadwal dihapus lalu dibuat lagi, stok lamanya tersambung kembali.
2. Jadwal yang **diubah** tetap memakai ID lamanya (stok ikut berganti nama
   lewat `MedicineStockService.updateMedicineInfo`).
3. Obat baru mendapat ID seperti `med-captopril-25-mg`.

Data demo memakai ID yang sama dengan stok demo D5 (`med-amlodipin`,
`med-metformin`, `med-glimepirid`).

---

## 4. Hubungan dengan fitur lain

**D3 dan D5 (sudah tersambung).** `main.dart` memanggil
`connectMedicationFeatures()`. Setiap jadwal ditambah/diubah/dihapus:

```dart
medicineStocks.refresh();          // perkiraan habis dihitung ulang
medicationReminders.syncAll();     // pengingat disusun ulang
```

Tidak perlu memanggil apa pun lagi dari layar D2.

**D4 (Fauzan) — catat minum.** Gunakan `dosesOn()` untuk daftar dosis hari ini.
Setiap `ScheduledDose` punya `doseKey` yang **sama persis** dengan kunci
pengingat D3, contoh `sch-siti-amlo|2026-05-01|07:00`. Ini kunci yang aman untuk
catatan dosis:

```dart
for (final dose in medicationSchedules.dosesOn(patientId, DateTime.now())) {
  dose.doseKey;                 // simpan status minum dengan kunci ini
  dose.time;                    // jam minum
  dose.schedule.medicineId;     // untuk stok
  dose.schedule.doseAmount;     // jumlah yang mengurangi stok
}
```

Saat ini status di beranda pasien (`_statuses` di `patient_home_page.dart`)
masih disimpan sementara di layar dan hilang saat aplikasi ditutup. D4 tinggal
menggantinya dengan data catatan minum, lalu memanggil
`medicationReminders.cancelForTakenDose(...)` dan
`medicineStocks.consumeForTakenDose(...)` seperti di panduan D3/D5.

---

## 5. Perbaikan pada D3/D5 (Azfa) yang ikut dikerjakan

Saat D2 disambungkan, `syncAll()` jadi dipanggil setiap jadwal berubah, sehingga
beberapa bug di D3 jadi nyata. Sudah diperbaiki dan diberi test regresi:

1. **Dosis yang sudah diminum dijadwalkan ulang.** Setelah
   `cancelForTakenDose`/`cancelDoseKey`, membuka ulang aplikasi atau mengubah
   jadwal memasang lagi pengingatnya (dan bisa memicu event "belum dijawab"
   palsu ke keluarga). Sekarang dosis yang sudah ditangani diingat
   (`medication_reminder_handled_v1`) dan dilewati.
2. **Pengingat yang ditunda hilang** setelah `syncAll()`. Sekarang
   dipertahankan.
3. **Pengingat kedua yang sudah lewat** hilang tanpa event "belum dijawab"
   jika `syncAll()` dipanggil di luar `init()`. Sekarang diperiksa dulu.
4. **Perubahan jadwal saat penyusunan ulang masih berjalan** diabaikan. Sekarang
   penyusunan diulang sekali lagi setelah selesai.
5. D5: tambahan `updateMedicineInfo(...)` agar nama stok mengikuti jadwal; chip
   jumlah di formulir **ubah** stok tidak lagi berlabel "+30" padahal mengisi
   total 30.

---

## 6. Menjalankan dan menguji

```bash
flutter analyze
flutter test
flutter test test/medication_schedule_service_test.dart
flutter test test/medication_schedule_widget_test.dart
```

Uji manual singkat: masuk sebagai **Pasien** demo → menu **Jadwal Obat** →
**Tambah obat** → isi "Captopril", "25 mg", pilih 2x sehari, isi jumlah 20 →
Simpan. Obat muncul di daftar, di "Jadwal hari ini", dan di **Stok Obat**
(20 tablet, perkiraan habis 10 hari).

## 7. Keterbatasan

- Jumlah sekali minum masih bilangan bulat (belum mendukung ½ tablet), mengikuti
  model stok D5.
- Keluarga hanya bisa melihat jadwal. Mengubah jadwal atas nama pasien (dan
  pemberitahuan ke pasien) bisa ditambahkan bersama AI-1/backend.
- Status sudah/belum/terlewat masih sementara sampai D4 selesai.
