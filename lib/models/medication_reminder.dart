/// Jenis notifikasi pengingat obat.
enum ReminderKind {
  /// Notifikasi pada jam minum obat.
  primary,

  /// Notifikasi ulang 30 menit setelah notifikasi pertama.
  followUp,

  /// Notifikasi baru karena pasien menunda dosis.
  postponed,
}

/// Satu notifikasi yang sudah dijadwalkan dan dicatat oleh aplikasi.
///
/// Catatan ini disimpan di SharedPreferences agar saat aplikasi dibuka lagi
/// kita tahu notifikasi mana yang harus dibatalkan atau dijadwalkan ulang.
class ScheduledReminder {
  const ScheduledReminder({
    required this.notificationId,
    required this.doseKey,
    required this.patientId,
    required this.scheduleId,
    required this.medicineId,
    required this.medicineName,
    required this.strength,
    required this.doseAmount,
    required this.doseUnit,
    required this.instruction,
    required this.scheduledAt,
    required this.kind,
  });

  /// ID notifikasi yang dipakai plugin. Dibuat unik oleh service.
  final int notificationId;

  /// Kunci unik kejadian minum obat, lihat `MedicationSchedule.doseKeyFor`.
  final String doseKey;

  final String patientId;
  final String scheduleId;
  final String medicineId;
  final String medicineName;
  final String strength;
  final int doseAmount;
  final String doseUnit;
  final String instruction;

  final DateTime scheduledAt;
  final ReminderKind kind;

  bool get isFollowUp => kind != ReminderKind.primary;

  String get title => switch (kind) {
    ReminderKind.primary => 'Waktunya minum obat',
    ReminderKind.followUp => 'Pengingat obat kedua',
    ReminderKind.postponed => 'Pengingat obat yang ditunda',
  };

  String get body {
    final dose = '$doseAmount $doseUnit';
    final name = strength.isEmpty ? medicineName : '$medicineName $strength';
    return switch (kind) {
      ReminderKind.primary =>
        '$name · $dose${instruction.isEmpty ? '' : ' · $instruction'}',
      ReminderKind.followUp =>
        'Sudah minum $name? Buka RawatBareng untuk mencatat atau menunda.',
      ReminderKind.postponed =>
        'Waktu yang kamu tunda sudah tiba. Minum $name ($dose) sekarang?',
    };
  }

  Map<String, dynamic> toJson() => {
    'notificationId': notificationId,
    'doseKey': doseKey,
    'patientId': patientId,
    'scheduleId': scheduleId,
    'medicineId': medicineId,
    'medicineName': medicineName,
    'strength': strength,
    'doseAmount': doseAmount,
    'doseUnit': doseUnit,
    'instruction': instruction,
    'scheduledAt': scheduledAt.toIso8601String(),
    'kind': kind.name,
  };

  factory ScheduledReminder.fromJson(Map<String, dynamic> json) =>
      ScheduledReminder(
        notificationId: json['notificationId'] as int,
        doseKey: json['doseKey'] as String,
        patientId: json['patientId'] as String,
        scheduleId: json['scheduleId'] as String,
        medicineId: json['medicineId'] as String,
        medicineName: json['medicineName'] as String,
        strength: json['strength'] as String? ?? '',
        doseAmount: json['doseAmount'] as int? ?? 1,
        doseUnit: json['doseUnit'] as String? ?? 'tablet',
        instruction: json['instruction'] as String? ?? '',
        scheduledAt: DateTime.parse(json['scheduledAt'] as String),
        kind: ReminderKind.values.byName(json['kind'] as String),
      );
}

/// Event yang dikirim ketika dua pengingat sudah lewat tanpa respons.
///
/// D4 dapat mendengarkan event ini untuk menandai dosis sebagai terlewat.
/// D3 tidak mencatat status minum; itu tetap tanggung jawab D4.
class UnansweredDose {
  const UnansweredDose({
    required this.doseKey,
    required this.patientId,
    required this.scheduleId,
    required this.medicineId,
    required this.medicineName,
    required this.scheduledAt,
  });

  final String doseKey;
  final String patientId;
  final String scheduleId;
  final String medicineId;
  final String medicineName;
  final DateTime scheduledAt;

  Map<String, dynamic> toJson() => {
    'doseKey': doseKey,
    'patientId': patientId,
    'scheduleId': scheduleId,
    'medicineId': medicineId,
    'medicineName': medicineName,
    'scheduledAt': scheduledAt.toIso8601String(),
  };

  factory UnansweredDose.fromJson(Map<String, dynamic> json) => UnansweredDose(
    doseKey: json['doseKey'] as String,
    patientId: json['patientId'] as String,
    scheduleId: json['scheduleId'] as String,
    medicineId: json['medicineId'] as String,
    medicineName: json['medicineName'] as String,
    scheduledAt: DateTime.parse(json['scheduledAt'] as String),
  );
}
