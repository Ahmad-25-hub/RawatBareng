import '../utils.dart';

/// Satu jadwal kontrol ke dokter (fitur D6).
class ControlVisit {
  ControlVisit({
    required this.id,
    required this.patientId,
    required this.date,
    required this.place,
    this.doctor = '',
    this.note = '',
    this.referralReady = false,
    this.done = false,
  });

  final String id;
  final String patientId;
  final DateTime date;
  final String place; // contoh: "RSUD Kota"
  final String doctor; // contoh: "Poli Penyakit Dalam · dr. Hendra"
  final String note; // contoh: "Bawa buku kontrol"
  bool referralReady; // surat rujukan sudah siap?
  bool done; // sudah kontrol?

  /// Sisa hari menuju kontrol. 0 = hari ini, negatif = sudah lewat.
  int get daysLeft => dateOnly(date).difference(dateOnly(DateTime.now())).inDays;

  bool get isUpcoming => !done && daysLeft >= 0;

  /// Mulai H-7, pasien dan keluarga diingatkan mengurus surat rujukan.
  bool get needsReferralReminder => isUpcoming && daysLeft <= 7 && !referralReady;

  /// Tanggal pengingat H-7 dan H-3. Nanti dipakai fitur notifikasi (D3).
  List<DateTime> get reminderDates => [
        date.subtract(const Duration(days: 7)),
        date.subtract(const Duration(days: 3)),
      ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'patientId': patientId,
        'date': date.toIso8601String(),
        'place': place,
        'doctor': doctor,
        'note': note,
        'referralReady': referralReady,
        'done': done,
      };

  factory ControlVisit.fromJson(Map<String, dynamic> json) => ControlVisit(
        id: json['id'],
        patientId: json['patientId'],
        date: DateTime.parse(json['date']),
        place: json['place'],
        doctor: json['doctor'] ?? '',
        note: json['note'] ?? '',
        referralReady: json['referralReady'] ?? false,
        done: json['done'] ?? false,
      );
}
