# Panduan Developer: Pengingat Obat (D3) dan Stok Obat (D5)

Dokumen ini menjelaskan pekerjaan **Azfa** untuk fitur **D3 (Pengingat Obat)** dan
**D5 (Stok Obat)** pada aplikasi RawatBareng. Bagian yang menjadi tanggung jawab
anggota tim lain (D2, D4, D6, D7) tidak diimplementasikan di sini, tetapi
disediakan kontrak integrasinya.

Prinsip utama: **fitur dasar harus tetap berjalan walaupun layanan AI gagal atau
belum tersedia.** D3 dan D5 tidak memakai AI, backend baru, atau Firebase.

---

## 1. Ringkasan D3 — Pengingat Obat

D3 menjadwalkan notifikasi lokal pada jam minum obat:

1. Notifikasi utama muncul pada jam minum obat dan memakai suara notifikasi
   bawaan perangkat.
2. Notifikasi kedua dijadwalkan **30 menit** setelah notifikasi utama.
3. Notifikasi hanya dibuat untuk tanggal yang berada di antara tanggal mulai dan
   tanggal selesai obat.
4. Notifikasi dibatalkan ketika dosis dikonfirmasi diminum (dipanggil oleh D4).
5. Pengingat dapat ditunda 30 menit.
6. Semua notifikasi disusun ulang setiap aplikasi dibuka agar perubahan jadwal
   langsung terpasang.
7. Jika pengingat kedua sudah lewat dan belum ada respons, service mengirim
   event `UnansweredDose`. Event ini **bukan** catatan status minum; D4 tetap
   pemilik data tersebut.

Notifikasi memakai `flutter_local_notifications` dan `timezone`. Web tidak
mendukung penjadwalan notifikasi otomatis oleh browser, sehingga D3 otomatis
menonaktifkan penjadwalan di web dan halaman Pengingat menampilkan keterbatasan
tersebut.

---

## 2. Ringkasan D5 — Stok Obat

D5 menyimpan jumlah obat yang dimiliki pasien dan menghitung perkiraan kapan obat
habis.

Fitur yang sudah tersedia:

- Menyimpan stok per pasien dan per obat di `SharedPreferences`.
- Menambah stok setelah membeli/menebus obat.
- Mengubah jumlah stok total.
- Mengurangi stok **hanya** ketika D4 mengonfirmasi dosis benar-benar diminum.
- Mencegah satu ID dosis mengurangi stok dua kali.
- Memastikan stok tidak pernah negatif.
- Menghitung konsumsi harian dari jadwal D2 (tidak memakai angka hardcode).
- Memperkirakan tanggal stok habis.
- Menampilkan status **Stok aman**, **Stok menipis** (≤ 7 hari), **Stok habis**,
  atau **Belum ada jadwal**.
- Halaman stok pasien: lihat, tambah, dan ubah stok.
- Dashboard keluarga: daftar stok read-only.

---

## 3. Struktur File

### File baru

| File | Kegunaan |
|---|---|
| `lib/models/medication_schedule.dart` | Model jadwal obat dari D2 + jam minum + pembuatan kunci dosis. |
| `lib/models/medication_reminder.dart` | Model notifikasi terjadwal, jenis pengingat, dan event dosis belum dijawab. |
| `lib/models/medicine_stock.dart` | Model stok obat, status stok, dan ringkasan stok untuk UI. |
| `lib/services/medication_schedule_source.dart` | Kontrak sumber jadwal D2. (Adapter demo sementara sudah diganti service D2, lihat `docs/muh_d2_guide.md`.) |
| `lib/services/reminder_notification_gateway.dart` | Interface + implementasi nyata plugin notifikasi. |
| `lib/services/medication_reminder_service.dart` | Service D3: jadwalkan, batalkan, tunda, susun ulang. |
| `lib/services/medicine_stock_service.dart` | Service D5: simpan stok, kurangi stok, hitung perkiraan habis. |
| `lib/widgets/stock_widgets.dart` | Komponen stok yang dipakai pasien dan keluarga. |
| `lib/screens/stock/medicine_stock_page.dart` | Halaman stok pasien (read-only untuk keluarga). |
| `lib/screens/stock/stock_editor_sheet.dart` | Formulir tambah/ubah stok. |
| `lib/screens/reminder/reminder_page.dart` | Halaman status izin dan pengingat terjadwal. |
| `test/helpers/fake_medication.dart` | Gateway notifikasi dan sumber jadwal palsu untuk test. |
| `test/medication_reminder_service_test.dart` | Unit test D3. |
| `test/medicine_stock_service_test.dart` | Unit test D5. |
| `test/stock_and_reminder_widget_test.dart` | Widget test halaman stok dan pengingat. |
| `android/app/src/main/res/drawable/ic_stat_medication.xml` | Ikon notifikasi Android. |
| `docs/azfa_d3_d5_guide.md` | Dokumen ini. |

### File yang diubah

| File | Alasan |
|---|---|
| `lib/main.dart` | Inisialisasi jadwal, stok, dan pengingat saat aplikasi dibuka. |
| `lib/screens/patient/patient_home_page.dart` | Menu Stok Obat dan Pengingat aktif, ditambah pita peringatan stok menipis. |
| `lib/screens/family/family_home_page.dart` | Bagian Stok obat memakai data `MedicineStockService`, bukan data contoh. |
| `pubspec.yaml`, `pubspec.lock` | Menambah dependency notifikasi dan timezone. |
| `android/app/build.gradle.kts` | Desugaring, `compileSdk 37`, dan multiDex untuk plugin notifikasi. |
| `android/settings.gradle.kts` | Versi Android Gradle Plugin disesuaikan dengan plugin notifikasi. |
| `android/app/src/main/AndroidManifest.xml` | Izin notifikasi, alarm, reboot, dan receiver notifikasi terjadwal. |
| `ios/Runner/AppDelegate.swift` | Delegate notifikasi iOS agar notifikasi tampil saat aplikasi terbuka. |

---

## 4. Penjelasan Service

### 4.1 `MedicationReminderService` (D3)

Method penting:

```dart
// Menyiapkan plugin, membaca data lama, lalu menyusun ulang pengingat.
await medicationReminders.init();

// Menyusun ulang semua notifikasi dari jadwal terbaru.
// Notifikasi lama dibatalkan lebih dulu agar tidak ada duplikat.
final result = await medicationReminders.syncAll();

// Meminta izin notifikasi. Penolakan tidak melempar error.
final granted = await medicationReminders.requestPermissions();

// D4 memanggil ini setelah dosis dikonfirmasi diminum.
await medicationReminders.cancelForTakenDose(
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  scheduledAt: DateTime(2026, 5, 1, 7, 0),
  doseRecordId: 'dose-123',
);

// D4 memanggil ini ketika pasien menunda dosis.
await medicationReminders.postponeDose(
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  scheduledAt: DateTime(2026, 5, 1, 7, 0),
);

// D2 memanggil ini setelah jadwal berubah atau dihapus.
await medicationReminders.syncAll();
```

Method lain:

- `cancelDoseKey(String doseKey)` — pembatalan presisi jika D4 sudah menyimpan
  `doseKey`.
- `cancelForSchedule(String scheduleId)` — membatalkan semua notifikasi satu
  jadwal.
- `cancelAll()` — membatalkan hanya notifikasi yang dicatat D3. Method ini tidak
  memakai `cancelAll()` milik plugin agar notifikasi D6 tidak ikut terhapus.
- `updateSchedule(MedicationSchedule schedule)` — membatalkan notifikasi jadwal
  lama lalu memasang jadwal baru.
- `checkUnanswered()` — mendeteksi dosis yang sudah mendapat pengingat kedua
  tetapi belum direspons.
- `acknowledgeUnanswered(String doseKey)` — dipanggil D4 setelah event diproses.

Properti untuk UI:

- `pendingReminders`, `upcomingPrimaryReminders`, `upcomingFor(patientId)`
- `isSupported`, `isReady`, `permissionGranted`
- `unansweredReminders` (stream) dan `unansweredDoses` (daftar tersimpan)

### 4.2 `MedicineStockService` (D5)

```dart
final service = MedicineStockService(scheduleSource: medicationSchedules);
await service.init();

// Menambah stok yang baru dibeli.
await service.addStock(
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  medicineName: 'Amlodipin',
  strength: '5 mg',
  unit: 'tablet',
  amount: 30,
);

// Mengubah jumlah total.
await service.setQuantity(
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  quantity: 28,
);

// HANYA dipanggil D4 setelah dosis benar-benar diminum.
final result = await service.consumeForTakenDose(
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  doseRecordId: 'dose-123',
  amount: 1,
);

// Membaca stok dan perhitungannya.
final summaries = service.summariesOf('siti');
final days = service.daysRemainingFor('siti', 'med-amlodipin');
final runOut = service.estimatedRunOutDate('siti', 'med-amlodipin');
final level = service.levelFor('siti', 'med-amlodipin');
```

`StockConsumptionResult.status` bernilai:

- `reduced` — stok berkurang.
- `duplicate` — ID dosis sudah pernah diproses, stok tidak berubah.
- `notFound` — data stok obat belum ada.
- `invalid` — jumlah atau ID dosis tidak valid.

### 4.3 `MedicationScheduleSource` (kontrak D2)

D3 dan D5 hanya membaca jadwal lewat interface ini:

```dart
abstract class MedicationScheduleSource {
  List<MedicationSchedule> get allSchedules;
  List<MedicationSchedule> schedulesFor(String patientId);
}
```

> **Pembaruan (D2 sudah selesai):** implementasinya sekarang
> `MedicationScheduleService` di `lib/services/medication_schedule_service.dart`
> (global `medicationSchedules`). Adapter sementara
> `LocalMedicationScheduleAdapter` sudah dihapus; isi key lama
> `medication_schedule_adapter_v1` dipindahkan otomatis ke key D2
> `medication_schedules_v1` saat aplikasi pertama kali dibuka.

---

## 5. Model Data

### `MedicationSchedule`

```dart
MedicationSchedule(
  id: 'sch-siti-amlo',              // ID jadwal dari D2
  patientId: 'siti',
  medicineId: 'med-amlodipin',      // penghubung ke stok
  medicineName: 'Amlodipin',
  strength: '5 mg',
  doseAmount: 1,                    // 1 tablet sekali minum
  doseUnit: 'tablet',
  times: [MedicationTime(7, 0)],    // bisa lebih dari satu
  startDate: DateTime(2026, 5, 1),
  endDate: DateTime(2026, 7, 1),
  instruction: 'Sesudah makan',
);
```

`dailyDoseAmount` = `doseAmount × jumlah jam unik`.
`occurrencesBetween(from, to)` hanya menghasilkan waktu pada tanggal aktif.
`doseKeyFor(occurrence)` menghasilkan kunci stabil, contoh:

```text
sch-siti-amlo|2026-05-01|07:00
```

Kunci ini dipakai untuk mencegah notifikasi ganda dan untuk integrasi D4.

### `MedicineStock`

```dart
MedicineStock(
  id: 'stock-siti-med-amlodipin',
  patientId: 'siti',
  medicineId: 'med-amlodipin',
  medicineName: 'Amlodipin',
  strength: '5 mg',
  quantity: 30,
  unit: 'tablet',
  updatedAt: DateTime.now(),
);
```

### `MedicineStockSummary`

Ringkasan yang sudah dihitung service:

- `level` — `aman`, `menipis`, `habis`, atau `tidakDiketahui`.
- `daysRemaining` — `null` jika belum ada jadwal aktif.
- `runOutDate` — `null` jika belum ada jadwal aktif.
- `dailyDose` — total dosis per hari dari jadwal.

---

## 6. Alur Notifikasi D3

1. `main()` memanggil `medicationReminders.init()`.
2. Service membaca daftar notifikasi yang tercatat dari SharedPreferences.
3. Service memeriksa event dosis yang belum dijawab (jika ada).
4. Service meminta gateway menyiapkan plugin dan zona waktu perangkat.
5. `syncAll()` membatalkan semua notifikasi yang dicatat D3.
6. Service membaca seluruh jadwal dari `MedicationScheduleSource`.
7. Untuk setiap kejadian minum dalam 14 hari ke depan:
   - buat notifikasi utama pada jam minum;
   - buat notifikasi kedua 30 menit setelahnya;
   - lewati jika tanggal di luar `startDate`–`endDate`.
8. Notifikasi diurutkan, dibatasi maksimal 56 (batas aman iOS), lalu dijadwalkan.
9. Daftar notifikasi yang berhasil disimpan kembali ke SharedPreferences.
10. Saat aplikasi dibuka lagi, langkah 5–9 diulang.

Jika jadwal berubah:

```dart
await medicationReminders.syncAll();
```

Jika jadwal dihapus, panggil `cancelForSchedule(scheduleId)` lalu `syncAll()`.

### Mengapa pengingat kedua dijadwalkan langsung?

Notifikasi lokal tidak memberi tahu aplikasi ketika notifikasi **ditampilkan**;
plugin hanya memberi callback ketika notifikasi **diketuk**. Karena itu D3
menjadwalkan pengingat kedua langsung pada saat penjadwalan. Jika D4 lebih dulu
mengonfirmasi dosis diminum, D4 memanggil `cancelForTakenDose(...)` dan pengingat
kedua dibatalkan.

### Kapan event "belum dijawab" muncul?

`checkUnanswered()` mencari notifikasi kedua yang waktunya sudah lewat dan belum
dibatalkan. Event dikirim satu kali per `doseKey`. Karena aplikasi tidak berjalan
terus di background, pemeriksaan terjadi saat aplikasi dibuka atau saat method
dipanggil. Ini keterbatasan local notification, bukan pencatatan status dosis.

---

## 7. Cara Menghitung Stok D5

Konsumsi harian diambil dari jadwal D2 yang aktif pada hari ini:

```text
konsumsi harian = jumlah obat per sekali minum × jumlah jam minum per hari
```

Contoh:

| Obat | Stok | Dosis | Jadwal | Konsumsi/hari | Sisa hari |
|---|---:|---:|---|---:|---:|
| Amlodipin | 30 | 1 tablet | 07.00 | 1 | 30 |
| Metformin | 30 | 1 tablet | 07.00, 19.00 | 2 | 15 |
| Obat X | 30 | 2 tablet | 07.00, 19.00 | 4 | 7 (menipis) |

Rumus:

```text
sisa hari = stok ÷ konsumsi harian   (dibulatkan ke bawah)
tanggal habis = hari ini + sisa hari
```

Status:

- `quantity <= 0` → **habis**
- tidak ada jadwal aktif → **tidakDiketahui** (perkiraan tidak ditampilkan)
- `sisa hari <= 7` → **menipis**
- selain itu → **aman**

Stok berkurang hanya lewat `consumeForTakenDose(...)`. Method ini menyimpan
pasangan `patientId::doseRecordId`; pemanggilan ulang dengan ID yang sama
mengembalikan `duplicate` tanpa mengubah stok.

---

## 8. Cara Menjalankan dan Menguji

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Pengujian otomatis yang tersedia:

```bash
# Unit test D3
flutter test test/medication_reminder_service_test.dart

# Unit test D5
flutter test test/medicine_stock_service_test.dart

# Widget test halaman stok dan pengingat
flutter test test/stock_and_reminder_widget_test.dart

# Seluruh test
flutter test
```

Yang diuji D3:

- notifikasi utama dan pengingat kedua 30 menit;
- tidak ada notifikasi ganda saat disusun ulang;
- pembatalan pengingat;
- tidak ada notifikasi setelah tanggal selesai;
- perubahan jadwal menghapus notifikasi lama;
- penolakan izin tidak crash;
- penundaan 30 menit;
- event belum dijawab hanya sekali;
- perangkat tanpa dukungan notifikasi tidak crash.

Yang diuji D5:

- simpan lalu baca kembali;
- tambah stok;
- stok hanya berkurang setelah konfirmasi;
- dosis dilewati/invalid tidak mengurangi stok;
- stok tidak negatif;
- satu ID dosis tidak mengurangi dua kali;
- perkiraan habis (30 ÷ 2 = 15 hari);
- dosis lebih dari satu tablet;
- tanpa jadwal aktif;
- batas status 7 hari;
- isolasi data antar pasien;
- perubahan jadwal memperbarui perkiraan.

### Menguji notifikasi di HP

1. Jalankan aplikasi di Android/iOS (bukan web).
2. Buka menu **Pengingat**.
3. Tekan **Izinkan notifikasi**.
4. Tekan **Jadwalkan ulang**.
5. Pastikan ada daftar pengingat terjadwal.
6. Untuk uji cepat, ubah sementara jam pada data demo D2 mendekati waktu
   sekarang, lalu buka ulang aplikasi.
7. Setelah notifikasi muncul, tekan **Sudah minum** (setelah D4 terintegrasi)
   dan pastikan pengingat kedua tidak muncul.

Di Android 12+, izin alarm tepat waktu dapat diberikan lewat pengaturan aplikasi.
Jika izin tersebut tidak diberikan, D3 otomatis memakai jadwal inexact.

---

## 9. Dependency yang Ditambahkan

| Dependency | Versi | Kegunaan |
|---|---|---|
| `flutter_local_notifications` | `^23.0.4` | Menjadwalkan notifikasi lokal, suara, izin, dan pembatalan. |
| `timezone` | `^0.11.2` | `TZDateTime` untuk `zonedSchedule` dan zona waktu perangkat. |
| `flutter_timezone` | `^5.1.1` | Membaca nama zona waktu perangkat (contoh `Asia/Jakarta`). |

Tidak ada backend, Firebase, atau layanan AI baru.

Konfigurasi Android yang perlu dijaga:

- `compileSdk = 37` (kebutuhan plugin versi 23).
- `isCoreLibraryDesugaringEnabled = true` dan `desugar_jdk_libs:2.1.4`.
- Izin `POST_NOTIFICATIONS`, `VIBRATE`, `RECEIVE_BOOT_COMPLETED`, dan
  `SCHEDULE_EXACT_ALARM`.
- Receiver `ScheduledNotificationReceiver` dan
  `ScheduledNotificationBootReceiver`.
- `android/build.gradle.kts` mematikan Kotlin incremental compilation **hanya
  untuk subproject plugin**. Ini workaround Windows ketika project berada di
  drive `D:` sedangkan pub cache di drive `C:`; tanpa workaround, Kotlin gagal
  menulis cache karena path plugin dan folder `android/` berada di root drive
  berbeda. Modul `:app` tetap memakai incremental compilation.

Konfigurasi iOS:

- `UNUserNotificationCenter.current().delegate` diatur di `AppDelegate.swift`.
- Izin diminta lewat `requestPermissions()` (bukan otomatis saat aplikasi
  dibuka), supaya dialog izin tidak muncul tiba-tiba.

---

## 10. Menghubungkan D3 dengan D2 dan D4

### D3 ← D2 (Muhammad)

D3 membutuhkan:

- `id` jadwal;
- `patientId`;
- `medicineId`;
- `medicineName`;
- `strength`;
- `doseAmount` dan `doseUnit`;
- daftar jam minum;
- `startDate` dan `endDate`.

> **Pembaruan:** D2 sudah terhubung langsung. `main.dart`
> (`connectMedicationFeatures()`) mendengarkan `medicationSchedules`; setiap
> jadwal berubah, `medicineStocks.refresh()` dan `medicationReminders.syncAll()`
> dipanggil otomatis. Dua cara di bawah ini tidak perlu dipakai lagi.

**Cara tercepat (direkomendasikan untuk proyek ini):** setelah D2 menyimpan
perubahan, teruskan salinan jadwal ke adapter, lalu susun ulang pengingat.

```dart
medicationSchedules.replaceAll(d2Schedules.allSchedules);
await medicationReminders.syncAll();
medicineStocks.refresh();
```

**Cara yang lebih rapi:** buat kelas `D2MedicationScheduleSource` yang
mengimplementasikan `MedicationScheduleSource`, lalu suntikkan ke service:

```dart
final source = D2MedicationScheduleSource(d2Service);
final reminders = MedicationReminderService(scheduleSource: source);
final stocks = MedicineStockService(scheduleSource: source);
```

Jika D2 memakai `medicineId` yang berbeda, jangan ubah `med-amlodipin` dan
`med-metformin` di data demo. Buat pemetaan yang jelas agar stok tidak
kehilangan hubungan dengan obat.

### D3 ↔ D4 (Fauzan)

D4 tidak boleh mengurangi stok atau membatalkan pengingat hanya karena
notifikasi muncul. Lakukan setelah pasien menekan **Sudah minum** dan D4
menyimpan catatan dosis.

```dart
Future<void> onDoseTaken(DoseRecord record, MedicationSchedule schedule) async {
  // 1. Batalkan pengingat utama + pengingat kedua.
  await medicationReminders.cancelForTakenDose(
    patientId: record.patientId,
    medicineId: schedule.medicineId,
    scheduledAt: record.scheduledAt,
    doseRecordId: record.id,
  );

  // 2. Kurangi stok satu kali saja.
  final result = await medicineStocks.consumeForTakenDose(
    patientId: record.patientId,
    medicineId: schedule.medicineId,
    doseRecordId: record.id,
    amount: schedule.doseAmount,
  );

  if (result.status == StockConsumptionStatus.notFound) {
    // Tampilkan pesan bahwa data stok belum ada; jangan anggap stok 0.
  }
}
```

Saat pasien menunda:

```dart
await medicationReminders.postponeDose(
  patientId: record.patientId,
  medicineId: schedule.medicineId,
  scheduledAt: record.scheduledAt,
);
```

Saat D4 ingin menangani dosis yang tidak dijawab:

```dart
// Event yang terdeteksi saat aplikasi dibuka tetap tersimpan di daftar ini.
for (final event in medicationReminders.unansweredDoses) {
  await d4.markAsMissed(event.doseKey);
  await medicationReminders.acknowledgeUnanswered(event.doseKey);
}

// Untuk event baru selama aplikasi berjalan:
medicationReminders.unansweredReminders.listen((event) async {
  await d4.markAsMissed(event.doseKey);
  await medicationReminders.acknowledgeUnanswered(event.doseKey);
});
```

---

## 11. Menghubungkan D5 dengan D2 dan D4

### D5 ← D2

D5 memakai jadwal aktif untuk menghitung konsumsi harian. Jika D2 mengubah jam,
dosis, atau tanggal selesai:

```dart
medicationSchedules.replaceAll(d2Schedules.allSchedules);
medicineStocks.refresh(); // UI stok menghitung ulang
```

Tidak perlu mengubah stok ketika jadwal berubah. Stok hanya berubah karena
pembelian/penebusan atau karena dosis dikonfirmasi diminum.

### D5 ← D4

Gunakan `doseRecordId` yang **stabil dan unik** untuk setiap catatan dosis.
Contoh yang aman: `doseKey` D3 atau ID record dari D4.

```dart
final result = await medicineStocks.consumeForTakenDose(
  patientId: patientId,
  medicineId: medicineId,
  doseRecordId: doseRecord.id,
  amount: doseAmount,
);
```

Aturan penting:

- Jangan panggil method ini saat notifikasi hanya **ditampilkan**.
- Jangan panggil saat pasien membuka aplikasi.
- Jangan panggil untuk dosis yang ditunda, dilewati, atau belum dijawab.
- Panggil tepat satu kali setelah konfirmasi "sudah minum".
- Jika event yang sama diproses ulang, service mengembalikan `duplicate`.

---

## 12. Keterbatasan Implementasi Saat Ini

1. ~~**D2 belum tersedia.**~~ Sudah selesai: jadwal berasal dari
   `MedicationScheduleService` (lihat `docs/muh_d2_guide.md`).
2. **D4 belum tersedia.** Tombol "Sudah minum" di dashboard masih memakai data
   contoh. Pengurangan stok dan pembatalan pengingat belum dipanggil dari UI
   sampai D4 terintegrasi. Service dan kontraknya sudah siap.
3. **Tidak ada sinkronisasi lintas perangkat.** Stok dan pengingat hanya ada di
   HP pasien. Keluarga melihat data dari perangkat yang sama (mode demo lokal).
   Notifikasi ke HP keluarga membutuhkan backend/push notification.
4. **Web tidak bisa menjadwalkan notifikasi.** Browser tidak mendukung
   penjadwalan lokal seperti Android/iOS. Halaman Pengingat menampilkan
   keterbatasan ini; fitur dasar lain tetap berjalan.
5. **Batas iOS 64 notifikasi.** D3 membatasi 56 notifikasi dan menyusun ulang
   saat aplikasi dibuka. Jika aplikasi tidak dibuka lebih dari 14 hari,
   pengingat berikutnya tidak dijadwalkan.
6. **Pengingat kedua dijadwalkan langsung.** Jika pengguna menutup notifikasi
   tanpa memberi respons, pengingat kedua tetap muncul. Jika dosis sudah
   diminum, D4 harus memanggil `cancelForTakenDose`.
7. **Event "belum dijawab" tidak real-time.** Aplikasi tidak berjalan terus di
   background. Event diperiksa saat aplikasi dibuka atau saat
   `checkUnanswered()` dipanggil.
8. **Izin alarm tepat waktu.** Android 12+ dapat membatasi exact alarm. D3
   memakai fallback inexact, sehingga notifikasi bisa bergeser beberapa menit.
9. **Beberapa OEM Android** (misalnya Xiaomi/Huawei) dapat membatasi aplikasi di
   background. Pengguna perlu mengizinkan RawatBareng berjalan di background.
10. **Satu satuan stok per obat.** Model belum mendukung konversi antarsatuan
    (misalnya blister ke tablet).
11. **Belum ada notifikasi stok menipis terpisah.** Status menipis tampil di
    dashboard dan halaman stok. Notifikasi lokal untuk stok menipis dapat
    ditambahkan kemudian memakai gateway yang sama.
12. **Tidak ada pull request.** Branch hanya di-push; pembuatan PR dilakukan
    manual oleh pemilik repository.
13. **Suara notifikasi mengikuti pengaturan HP.** D3 memakai suara notifikasi
    bawaan, bukan alarm yang memaksa berbunyi saat mode senyap atau Do Not
    Disturb aktif. Untuk alarm yang benar-benar memaksa, diperlukan kanal
    khusus dan kebijakan izin tambahan.

---

## 13. Tips Belajar Kode

Urutan yang disarankan:

1. `lib/models/medication_schedule.dart` — pahami `times`, `occurrencesBetween`,
   dan `doseKeyFor`.
2. `lib/services/medication_reminder_service.dart` — mulai dari `syncAll()` dan
   `_draftsForSchedule()`, lalu `cancelForTakenDose()`.
3. `lib/services/reminder_notification_gateway.dart` — lihat bagaimana
   `zonedSchedule` memakai `TZDateTime` dan bagaimana izin ditangani.
4. `lib/services/medicine_stock_service.dart` — pahami `dailyDoseFor`,
   `estimatedRunOutDate`, dan idempotensi `consumeForTakenDose`.
5. `test/helpers/fake_medication.dart` — contoh dependency injection sederhana
   agar logika bisa diuji tanpa plugin asli.

Pola yang dipakai konsisten dengan repository: service `ChangeNotifier`,
SharedPreferences, JSON serialization, dan layar yang memakai `ListenableBuilder`.
