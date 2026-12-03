import '../models/medication_schedule.dart';
import '../utils.dart';

// DATA CONTOH untuk tampilan dashboard.
// Jadwal obat (D2), stok obat (D5), jadwal kontrol (D6), dan catatan
// kesehatan (D7) sudah memakai data asli dari services/. Yang masih contoh:
// status minum (menunggu D4), kepatuhan, riwayat 7 hari, dan ringkasan AI.

enum DoseStatus { sudah, belum, terlewat }

/// Satu dosis pada hari ini beserta status minumnya.
///
/// Jam dan obatnya berasal dari jadwal asli (D2). Statusnya masih sementara
/// sampai fitur catat minum (D4) menyimpannya berdasarkan [doseKey].
class Dose {
  const Dose(this.scheduled, [this.status = DoseStatus.belum]);

  final ScheduledDose scheduled;
  final DoseStatus status;

  MedicationSchedule get schedule => scheduled.schedule;

  /// Contoh: "07.00"
  String get time => formatTime(scheduled.time);

  /// Kunci dosis yang sama dengan pengingat D3.
  String get doseKey => scheduled.doseKey;
}

enum DayResult { lengkap, sebagian, terlewat }

class SampleData {
  static const adherence = '86%'; // 18 dari 21 dosis

  // Riwayat 7 hari, dari 6 hari lalu sampai hari ini
  static const weekResults = [
    DayResult.lengkap,
    DayResult.lengkap,
    DayResult.sebagian,
    DayResult.lengkap,
    DayResult.terlewat,
    DayResult.lengkap,
    DayResult.sebagian,
  ];

  static List<String> get lastSevenDays => [
        for (var i = 6; i >= 0; i--) shortDay(DateTime.now().subtract(Duration(days: i))),
      ];

  // Contoh ringkasan mingguan (nanti dibuat oleh AI-3)
  static String weeklySummary(String name) =>
      'Minggu ini $name minum 18 dari 21 dosis (86%). Obat malam beberapa kali '
      'terlewat di akhir pekan. Tensi rata-rata 141/89, sedikit di atas biasanya. '
      'Stok Amlodipin habis 4 hari lagi.';

  static const suggestions = [
    'Majukan pengingat obat malam ke pukul 18.30.',
    'Segera urus rujukan untuk menebus Amlodipin.',
  ];
}
