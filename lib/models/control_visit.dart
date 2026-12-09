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
    this.clinicId,
    this.clinicName,
  });

  final String id;
  final String patientId;
  final DateTime date;
  final String place; // contoh: "RSUD Kota"
  final String doctor; // contoh: "Poli Penyakit Dalam · dr. Hendra"
  final String note; // contoh: "Bawa buku kontrol"
  final bool referralReady; // surat rujukan sudah siap?
  final bool done; // sudah kontrol?

  /// Terisi jika jadwal ini dibuat oleh klinik lewat dashboard web.
  final String? clinicId;

  /// Nama klinik pembuat jadwal, contoh: "Klinik Sehat Bersama".
  final String? clinicName;

  bool get fromClinic => clinicId != null;

  ControlVisit copyWith({bool? referralReady, bool? done}) => ControlVisit(
        id: id,
        patientId: patientId,
        date: date,
        place: place,
        doctor: doctor,
        note: note,
        referralReady: referralReady ?? this.referralReady,
        done: done ?? this.done,
        clinicId: clinicId,
        clinicName: clinicName,
      );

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
        'clinicId': clinicId,
        'clinicName': clinicName,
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
        clinicId: json['clinicId'],
        clinicName: json['clinicName'],
      );

  /// Kolom untuk tabel `control_visits` di Supabase. Waktu dikirim UTC.
  /// `clinic_id` tidak dikirim: hanya diisi saat klinik membuat jadwal.
  Map<String, dynamic> toRow() => {
        'id': id,
        'patient_id': patientId,
        'visit_at': date.toUtc().toIso8601String(),
        'place': place,
        'doctor': doctor,
        'note': note,
        'referral_ready': referralReady,
        'done': done,
      };

  /// Dari satu baris `control_visits`, diambil bersama `clinics(name)`.
  factory ControlVisit.fromRow(Map<String, dynamic> row) => ControlVisit(
        id: row['id'] as String,
        patientId: row['patient_id'] as String,
        date: DateTime.parse(row['visit_at'] as String).toLocal(),
        place: row['place'] as String,
        doctor: row['doctor'] as String? ?? '',
        note: row['note'] as String? ?? '',
        referralReady: row['referral_ready'] as bool? ?? false,
        done: row['done'] as bool? ?? false,
        clinicId: row['clinic_id'] as String?,
        clinicName: (row['clinics'] as Map<String, dynamic>?)?['name'] as String?,
      );
}
