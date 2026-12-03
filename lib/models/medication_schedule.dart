import '../utils.dart';

/// Jam minum obat dalam sehari, misalnya pukul 07.00.
///
/// Kelas ini sengaja tidak memakai `TimeOfDay` dari Flutter supaya model
/// tetap bisa diuji dengan `dart test` tanpa menjalankan widget.
class MedicationTime implements Comparable<MedicationTime> {
  const MedicationTime(this.hour, this.minute);

  final int hour;
  final int minute;

  /// Contoh: "07.00" (memakai titik seperti format jam di aplikasi).
  String get label =>
      '${hour.toString().padLeft(2, '0')}.${minute.toString().padLeft(2, '0')}';

  /// Menggabungkan jam ini dengan tanggal tertentu.
  DateTime onDate(DateTime date) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  int get minutesOfDay => hour * 60 + minute;

  @override
  int compareTo(MedicationTime other) =>
      minutesOfDay.compareTo(other.minutesOfDay);

  Map<String, dynamic> toJson() => {'hour': hour, 'minute': minute};

  factory MedicationTime.fromJson(Map<String, dynamic> json) =>
      MedicationTime(json['hour'] as int, json['minute'] as int);
}

/// Satu jadwal obat (data milik fitur D2).
///
/// D3 dan D5 tidak membuat sistem jadwal sendiri. Selama D2 belum tersedia,
/// data ini diisi oleh adapter sederhana di
/// `services/medication_schedule_source.dart`. Saat D2 sudah jadi, cukup
/// buat implementasi [MedicationScheduleSource] yang membaca data D2.
class MedicationSchedule {
  const MedicationSchedule({
    required this.id,
    required this.patientId,
    required this.medicineId,
    required this.medicineName,
    required this.strength,
    required this.times,
    required this.startDate,
    required this.endDate,
    this.doseAmount = 1,
    this.doseUnit = 'tablet',
    this.instruction = '',
  });

  /// ID jadwal dari D2.
  final String id;

  /// ID pasien pemilik jadwal.
  final String patientId;

  /// ID obat yang stabil, dipakai untuk menghubungkan jadwal dengan stok.
  final String medicineId;

  final String medicineName;

  /// Kekuatan obat, contoh: "5 mg".
  final String strength;

  /// Berapa tablet per satu kali minum.
  final int doseAmount;

  /// Satuan dosis, contoh: "tablet" atau "kapsul".
  final String doseUnit;

  /// Jam-jam minum obat. Boleh lebih dari satu untuk obat 2x sehari.
  final List<MedicationTime> times;

  /// Tanggal mulai konsumsi (inklusif).
  final DateTime startDate;

  /// Tanggal terakhir konsumsi (inklusif).
  final DateTime endDate;

  /// Anjuran minum, contoh: "Sesudah makan".
  final String instruction;

  /// Jam unik dan sudah diurutkan, supaya jam ganda tidak membuat notifikasi
  /// dobel.
  List<MedicationTime> get uniqueTimes {
    final byMinutes = <int, MedicationTime>{
      for (final time in times) time.minutesOfDay: time,
    };
    return byMinutes.values.toList()..sort();
  }

  /// Total dosis yang diminum dalam satu hari menurut jadwal ini.
  int get dailyDoseAmount => doseAmount * uniqueTimes.length;

  bool get isActive => isActiveOn(DateTime.now());

  /// Jadwal berlaku pada [date] jika berada di antara tanggal mulai dan selesai.
  bool isActiveOn(DateTime date) {
    final day = dateOnly(date);
    return !day.isBefore(dateOnly(startDate)) &&
        !day.isAfter(dateOnly(endDate));
  }

  /// Semua waktu minum pada rentang [from] sampai [to].
  ///
  /// Hanya tanggal yang masih berada dalam tanggal mulai–selesai yang dibuat.
  /// Ini yang mencegah pengingat berjalan setelah obat habis masa konsumsinya.
  List<DateTime> occurrencesBetween(DateTime from, DateTime to) {
    final firstDay = dateOnly(from.isAfter(startDate) ? from : startDate);
    final lastDay = dateOnly(to.isBefore(endDate) ? to : endDate);
    if (lastDay.isBefore(firstDay)) return const [];

    final uniqueTimes = this.uniqueTimes;
    final result = <DateTime>[];
    for (
      var day = firstDay;
      !day.isAfter(lastDay);
      day = day.add(const Duration(days: 1))
    ) {
      for (final time in uniqueTimes) {
        final occurrence = time.onDate(day);
        if (occurrence.isBefore(from) || occurrence.isAfter(to)) continue;
        result.add(occurrence);
      }
    }
    return result;
  }

  /// Kunci unik untuk satu kejadian minum obat.
  ///
  /// Contoh: `sch-siti-amlo|2026-05-01|07:00`. Kunci ini dipakai untuk
  /// mencegah satu dosis mendapat dua pengingat dan untuk integrasi dengan D4.
  String doseKeyFor(DateTime occurrence) =>
      '$id|${occurrence.year.toString().padLeft(4, '0')}-'
      '${occurrence.month.toString().padLeft(2, '0')}-'
      '${occurrence.day.toString().padLeft(2, '0')}|'
      '${occurrence.hour.toString().padLeft(2, '0')}:'
      '${occurrence.minute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'patientId': patientId,
    'medicineId': medicineId,
    'medicineName': medicineName,
    'strength': strength,
    'doseAmount': doseAmount,
    'doseUnit': doseUnit,
    'times': [for (final time in times) time.toJson()],
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'instruction': instruction,
  };

  factory MedicationSchedule.fromJson(Map<String, dynamic> json) =>
      MedicationSchedule(
        id: json['id'] as String,
        patientId: json['patientId'] as String,
        medicineId: json['medicineId'] as String,
        medicineName: json['medicineName'] as String,
        strength: json['strength'] as String? ?? '',
        doseAmount: json['doseAmount'] as int? ?? 1,
        doseUnit: json['doseUnit'] as String? ?? 'tablet',
        times: [
          for (final item in json['times'] as List<dynamic>)
            MedicationTime.fromJson(item as Map<String, dynamic>),
        ],
        startDate: DateTime.parse(json['startDate'] as String),
        endDate: DateTime.parse(json['endDate'] as String),
        instruction: json['instruction'] as String? ?? '',
      );
}
