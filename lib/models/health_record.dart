/// Jenis catatan kesehatan (fitur D7).
enum RecordType { tensi, gulaDarah, keluhan }

/// Penilaian sederhana sebuah angka. Hanya panduan umum, bukan diagnosis.
enum RecordLevel { rendah, normal, tinggi }

/// Satu catatan: tensi, gula darah, atau keluhan.
class HealthRecord {
  HealthRecord({
    required this.id,
    required this.patientId,
    required this.type,
    required this.time,
    this.systolic,
    this.diastolic,
    this.sugar,
    this.note = '',
  });

  final String id;
  final String patientId;
  final RecordType type;
  final DateTime time;
  final int? systolic; // tensi angka atas
  final int? diastolic; // tensi angka bawah
  final int? sugar; // gula darah (mg/dL)
  final String note; // isi keluhan, atau catatan tambahan

  /// "140/90", "120", atau isi keluhan.
  String get valueText => switch (type) {
        RecordType.tensi => '$systolic/$diastolic',
        RecordType.gulaDarah => '$sugar',
        RecordType.keluhan => note,
      };

  String get unit => switch (type) {
        RecordType.tensi => 'mmHg',
        RecordType.gulaDarah => 'mg/dL',
        RecordType.keluhan => '',
      };

  /// null berarti tidak dinilai (keluhan, atau gula darah di rentang tengah).
  RecordLevel? get level => switch (type) {
        RecordType.tensi => bloodPressureLevel(systolic!, diastolic!),
        RecordType.gulaDarah => sugar! < 70
            ? RecordLevel.rendah
            : sugar! >= 200
                ? RecordLevel.tinggi
                : null,
        RecordType.keluhan => null,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'patientId': patientId,
        'type': type.name,
        'time': time.toIso8601String(),
        'systolic': systolic,
        'diastolic': diastolic,
        'sugar': sugar,
        'note': note,
      };

  factory HealthRecord.fromJson(Map<String, dynamic> json) => HealthRecord(
        id: json['id'],
        patientId: json['patientId'],
        type: RecordType.values.byName(json['type']),
        time: DateTime.parse(json['time']),
        systolic: json['systolic'],
        diastolic: json['diastolic'],
        sugar: json['sugar'],
        note: json['note'] ?? '',
      );

  /// Satu baris untuk tabel `health_records` di Supabase. Waktu dikirim UTC.
  Map<String, dynamic> toRow() => {
        'id': id,
        'patient_id': patientId,
        'type': type.name,
        'recorded_at': time.toUtc().toIso8601String(),
        'systolic': systolic,
        'diastolic': diastolic,
        'sugar': sugar,
        'note': note,
      };

  factory HealthRecord.fromRow(Map<String, dynamic> row) => HealthRecord(
        id: row['id'] as String,
        patientId: row['patient_id'] as String,
        type: RecordType.values.byName(row['type'] as String),
        time: DateTime.parse(row['recorded_at'] as String).toLocal(),
        systolic: row['systolic'] as int?,
        diastolic: row['diastolic'] as int?,
        sugar: row['sugar'] as int?,
        note: row['note'] as String? ?? '',
      );
}

/// Pesan kesalahan untuk angka tensi, atau null jika wajar. Dipakai formulir
/// catatan kesehatan dan lapor suara.
String? bloodPressureError(int? systolic, int? diastolic) {
  if (systolic == null || diastolic == null) return 'Isi angka tensi atas dan bawah';
  if (systolic < 50 || systolic > 260 || diastolic < 30 || diastolic > 160) {
    return 'Angka tensi sepertinya kurang tepat. Coba periksa lagi.';
  }
  if (systolic <= diastolic) return 'Angka atas harus lebih besar dari angka bawah';
  return null;
}

/// Pesan kesalahan untuk angka gula darah, atau null jika wajar.
String? sugarError(int? sugar) {
  if (sugar == null) return 'Isi angka gula darah';
  if (sugar < 20 || sugar > 600) return 'Angka gula darah sepertinya kurang tepat. Coba periksa lagi.';
  return null;
}

/// Batas umum: tinggi mulai 140/90, rendah di bawah 90/60.
RecordLevel bloodPressureLevel(int systolic, int diastolic) {
  if (systolic >= 140 || diastolic >= 90) return RecordLevel.tinggi;
  if (systolic < 90 || diastolic < 60) return RecordLevel.rendah;
  return RecordLevel.normal;
}
