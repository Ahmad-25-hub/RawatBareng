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

/// Aturan minum obat terhadap waktu makan (fitur D2).
///
/// Yang disimpan di [MedicationSchedule.instruction] adalah teks [instruction]
/// supaya notifikasi D3 bisa langsung membacakannya.
enum MealTiming {
  sebelumMakan('Sebelum makan', 'Sebelum makan'),
  saatMakan('Saat makan', 'Saat makan'),
  sesudahMakan('Sesudah makan', 'Sesudah makan'),
  bebas('Kapan saja', '');

  const MealTiming(this.label, this.instruction);

  /// Teks pada pilihan di formulir.
  final String label;

  /// Teks yang disimpan di jadwal. Kosong berarti tidak terikat waktu makan.
  final String instruction;

  /// Menebak pilihan dari teks anjuran yang sudah tersimpan.
  static MealTiming fromInstruction(String text) {
    final value = text.toLowerCase();
    if (value.contains('sebelum')) return MealTiming.sebelumMakan;
    if (value.contains('sesudah') || value.contains('setelah')) {
      return MealTiming.sesudahMakan;
    }
    if (value.contains('saat') || value.contains('bersama')) {
      return MealTiming.saatMakan;
    }
    return MealTiming.bebas;
  }
}

/// Satu jadwal obat (data milik fitur D2).
///
/// Disimpan dan dikelola oleh `MedicationScheduleService`. D3 dan D5 hanya
/// membacanya lewat [MedicationScheduleSource].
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
    this.note = '',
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

  /// Catatan tambahan dari pasien, contoh: "Diminum sebelum sarapan".
  final String note;

  /// Pilihan aturan makan yang sesuai dengan [instruction].
  MealTiming get mealTiming => MealTiming.fromInstruction(instruction);

  /// Contoh: "Sesudah makan", atau "Kapan saja" jika tidak ada anjuran.
  String get instructionLabel =>
      instruction.trim().isEmpty ? MealTiming.bebas.label : instruction;

  /// Contoh: "Amlodipin 5 mg".
  String get displayName =>
      strength.trim().isEmpty ? medicineName : '$medicineName $strength';

  /// Contoh: "1 tablet".
  String get doseLabel => '$doseAmount $doseUnit';

  /// Contoh: "2x sehari".
  String get frequencyLabel => '${uniqueTimes.length}x sehari';

  /// Contoh: "07.00 · 19.00".
  String get timesLabel => uniqueTimes.map((time) => time.label).join(' · ');

  /// Jadwal belum dimulai pada [date].
  bool notStartedOn(DateTime date) =>
      dateOnly(date).isBefore(dateOnly(startDate));

  /// Jadwal sudah selesai pada [date] (tanggal selesai sudah lewat).
  bool endedBefore(DateTime date) => dateOnly(date).isAfter(dateOnly(endDate));

  /// Lama konsumsi dalam hari, termasuk tanggal mulai dan selesai.
  int get durationDays =>
      dateOnly(endDate).difference(dateOnly(startDate)).inDays + 1;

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
    'note': note,
  };

  MedicationSchedule copyWith({
    String? id,
    String? medicineId,
    String? medicineName,
    String? strength,
    int? doseAmount,
    String? doseUnit,
    List<MedicationTime>? times,
    DateTime? startDate,
    DateTime? endDate,
    String? instruction,
    String? note,
  }) => MedicationSchedule(
    id: id ?? this.id,
    patientId: patientId,
    medicineId: medicineId ?? this.medicineId,
    medicineName: medicineName ?? this.medicineName,
    strength: strength ?? this.strength,
    doseAmount: doseAmount ?? this.doseAmount,
    doseUnit: doseUnit ?? this.doseUnit,
    times: times ?? this.times,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    instruction: instruction ?? this.instruction,
    note: note ?? this.note,
  );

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
        note: json['note'] as String? ?? '',
      );

  /// Satu baris untuk tabel `medication_schedules` di Supabase.
  Map<String, dynamic> toRow() => {
    'id': id,
    'patient_id': patientId,
    'medicine_id': medicineId,
    'medicine_name': medicineName,
    'strength': strength,
    'dose_amount': doseAmount,
    'dose_unit': doseUnit,
    'times': [for (final time in times) time.toJson()],
    'start_date': _dateText(startDate),
    'end_date': _dateText(endDate),
    'instruction': instruction,
    'note': note,
  };

  /// Dari satu baris tabel `medication_schedules`. Kolom `date` dibaca
  /// sebagai tengah malam waktu HP, sama seperti tanggal di aplikasi.
  factory MedicationSchedule.fromRow(Map<String, dynamic> row) =>
      MedicationSchedule(
        id: row['id'] as String,
        patientId: row['patient_id'] as String,
        medicineId: row['medicine_id'] as String,
        medicineName: row['medicine_name'] as String,
        strength: row['strength'] as String? ?? '',
        doseAmount: row['dose_amount'] as int? ?? 1,
        doseUnit: row['dose_unit'] as String? ?? 'tablet',
        times: [
          for (final item in row['times'] as List<dynamic>)
            MedicationTime.fromJson(item as Map<String, dynamic>),
        ],
        startDate: DateTime.parse(row['start_date'] as String),
        endDate: DateTime.parse(row['end_date'] as String),
        instruction: row['instruction'] as String? ?? '',
        note: row['note'] as String? ?? '',
      );

  /// Contoh: "2026-05-01".
  static String _dateText(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

/// Satu kali minum obat pada jam tertentu, diturunkan dari jadwal D2.
///
/// Dipakai untuk daftar "Jadwal hari ini". [doseKey] sama persis dengan kunci
/// yang dipakai D3, jadi D4 bisa memakainya untuk mencatat minum, membatalkan
/// pengingat, dan mengurangi stok.
class ScheduledDose {
  const ScheduledDose({required this.schedule, required this.time});

  final MedicationSchedule schedule;

  /// Tanggal dan jam minum.
  final DateTime time;

  String get doseKey => schedule.doseKeyFor(time);
}
