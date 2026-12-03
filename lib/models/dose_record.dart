/// Status satu dosis yang ditampilkan di layar.
enum DoseStatus {
  /// Belum ada jawaban. Status ini tidak disimpan sebagai catatan.
  belum,

  /// Sudah diminum.
  sudah,

  /// Ditunda; pasien akan diingatkan lagi.
  ditunda,

  /// Pasien memilih tidak meminum dosis ini.
  dilewati,

  /// Tidak ada jawaban sampai batas waktu habis.
  terlewat,
}

/// Dari mana jawaban dicatat.
enum DoseSource {
  /// Pasien menekan tombol.
  tombol,

  /// Jawaban suara (disiapkan untuk AI-2).
  suara,

  /// Ditandai terlewat oleh aplikasi.
  otomatis,
}

/// Catatan minum satu dosis (fitur D4).
///
/// Satu dosis (satu [doseKey]) hanya punya satu catatan. Catatan diperbarui
/// saat statusnya berubah, misalnya dari ditunda menjadi sudah.
class DoseRecord {
  const DoseRecord({
    required this.doseKey,
    required this.patientId,
    required this.scheduleId,
    required this.medicineId,
    required this.medicineName,
    required this.strength,
    required this.doseAmount,
    required this.doseUnit,
    required this.scheduledAt,
    required this.status,
    required this.recordedAt,
    this.source = DoseSource.tombol,
    this.postponedUntil,
    this.postponeCount = 0,
    this.note = '',
    this.stockPending = false,
  });

  /// Kunci dosis yang sama dengan D2 dan D3.
  final String doseKey;

  final String patientId;
  final String scheduleId;
  final String medicineId;

  /// Nama, kekuatan, dan dosis disalin dari jadwal supaya riwayat tetap
  /// terbaca walaupun jadwalnya diubah atau dihapus.
  final String medicineName;
  final String strength;
  final int doseAmount;
  final String doseUnit;

  /// Jam minum menurut jadwal.
  final DateTime scheduledAt;

  final DoseStatus status;

  /// Waktu status terakhir dicatat.
  final DateTime recordedAt;

  final DoseSource source;

  /// Diisi hanya saat status [DoseStatus.ditunda].
  final DateTime? postponedUntil;

  final int postponeCount;

  /// Keterangan tambahan, misalnya keluhan.
  final String note;

  /// True jika dosis sudah diminum tetapi pengurangan stok belum selesai.
  /// Diproses ulang saat aplikasi dibuka.
  final bool stockPending;

  String get displayName =>
      strength.trim().isEmpty ? medicineName : '$medicineName $strength';

  String get doseLabel => '$doseAmount $doseUnit';

  DoseRecord copyWith({bool? stockPending}) => DoseRecord(
    doseKey: doseKey,
    patientId: patientId,
    scheduleId: scheduleId,
    medicineId: medicineId,
    medicineName: medicineName,
    strength: strength,
    doseAmount: doseAmount,
    doseUnit: doseUnit,
    scheduledAt: scheduledAt,
    status: status,
    recordedAt: recordedAt,
    source: source,
    postponedUntil: postponedUntil,
    postponeCount: postponeCount,
    note: note,
    stockPending: stockPending ?? this.stockPending,
  );

  Map<String, dynamic> toJson() => {
    'doseKey': doseKey,
    'patientId': patientId,
    'scheduleId': scheduleId,
    'medicineId': medicineId,
    'medicineName': medicineName,
    'strength': strength,
    'doseAmount': doseAmount,
    'doseUnit': doseUnit,
    'scheduledAt': scheduledAt.toIso8601String(),
    'status': status.name,
    'recordedAt': recordedAt.toIso8601String(),
    'source': source.name,
    'postponedUntil': postponedUntil?.toIso8601String(),
    'postponeCount': postponeCount,
    'note': note,
    'stockPending': stockPending,
  };

  factory DoseRecord.fromJson(Map<String, dynamic> json) {
    final postponedUntil = json['postponedUntil'] as String?;
    return DoseRecord(
      doseKey: json['doseKey'] as String,
      patientId: json['patientId'] as String,
      scheduleId: json['scheduleId'] as String,
      medicineId: json['medicineId'] as String,
      medicineName: json['medicineName'] as String,
      strength: json['strength'] as String? ?? '',
      doseAmount: json['doseAmount'] as int? ?? 1,
      doseUnit: json['doseUnit'] as String? ?? 'tablet',
      scheduledAt: DateTime.parse(json['scheduledAt'] as String),
      status: DoseStatus.values.byName(json['status'] as String),
      recordedAt: DateTime.parse(json['recordedAt'] as String),
      source: DoseSource.values.byName(json['source'] as String? ?? 'tombol'),
      postponedUntil: postponedUntil == null
          ? null
          : DateTime.parse(postponedUntil),
      postponeCount: json['postponeCount'] as int? ?? 0,
      note: json['note'] as String? ?? '',
      stockPending: json['stockPending'] as bool? ?? false,
    );
  }
}

/// Ringkasan kepatuhan yang dihitung kode (bukan AI).
class AdherenceSummary {
  const AdherenceSummary({this.taken = 0, this.skipped = 0, this.missed = 0});

  final int taken;
  final int skipped;
  final int missed;

  /// Dosis yang sudah punya hasil akhir. Dosis ditunda belum dihitung.
  int get total => taken + skipped + missed;

  /// 0–100, atau null jika belum ada data.
  int? get percent => total == 0 ? null : (taken * 100 / total).round();

  String get percentLabel => percent == null ? '-' : '$percent%';
}
