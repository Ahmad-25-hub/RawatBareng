import '../utils.dart';
import 'medication_schedule.dart';

/// Status satu dosis obat (fitur D4 Catat minum).
enum DoseStatus {
  belum('Belum'),
  ditunda('Ditunda'),
  sudah('Sudah'),
  dilewati('Dilewati'),
  terlewat('Terlewat');

  const DoseStatus(this.label);

  final String label;

  /// Sudah selesai: diminum, sengaja dilewati, atau tidak dijawab.
  bool get isFinal => this == sudah || this == dilewati || this == terlewat;

  /// Masih menunggu jawaban pasien.
  bool get isOpen => this == belum || this == ditunda;
}

/// Jawaban pasien untuk satu dosis, lengkap dengan waktunya.
class DoseLog {
  const DoseLog({required this.doseKey, required this.patientId, required this.status, required this.time});

  /// Kunci dosis dari D2, sama dengan kunci pengingat D3.
  /// Contoh: `sch-siti-amlo|2026-05-01|07:00`.
  final String doseKey;
  final String patientId;

  /// sudah, ditunda, dilewati, atau terlewat.
  final DoseStatus status;

  /// Waktu pasien menjawab.
  final DateTime time;

  Map<String, dynamic> toJson() => {
    'doseKey': doseKey,
    'patientId': patientId,
    'status': status.name,
    'time': time.toIso8601String(),
  };

  factory DoseLog.fromJson(Map<String, dynamic> json) => DoseLog(
    doseKey: json['doseKey'] as String,
    patientId: json['patientId'] as String,
    status: DoseStatus.values.byName(json['status'] as String),
    time: DateTime.parse(json['time'] as String),
  );

  /// Satu baris untuk tabel `dose_logs` di Supabase. Waktu dikirim dalam UTC.
  Map<String, dynamic> toRow() => {
    'patient_id': patientId,
    'dose_key': doseKey,
    'status': status.name,
    'answered_at': time.toUtc().toIso8601String(),
  };

  factory DoseLog.fromRow(Map<String, dynamic> row) => DoseLog(
    doseKey: row['dose_key'] as String,
    patientId: row['patient_id'] as String,
    status: DoseStatus.values.byName(row['status'] as String),
    time: DateTime.parse(row['answered_at'] as String).toLocal(),
  );
}

/// Satu dosis pada hari tertentu beserta statusnya, siap ditampilkan.
class Dose {
  const Dose(this.scheduled, {this.status = DoseStatus.belum, this.log});

  final ScheduledDose scheduled;
  final DoseStatus status;
  final DoseLog? log;

  MedicationSchedule get schedule => scheduled.schedule;

  /// Contoh: "07.00"
  String get time => formatTime(scheduled.time);

  String get doseKey => scheduled.doseKey;

  /// Jam minumnya sudah tiba. Tombol Tunda baru muncul setelah ini, supaya
  /// pengingat jam aslinya tidak ikut terhapus.
  bool get isDue => !DateTime.now().isBefore(scheduled.time);

  /// Keterangan singkat jawaban pasien, contoh "Diminum 07.05".
  String? get note {
    final log = this.log;
    return switch (status) {
      DoseStatus.sudah when log != null => 'Diminum ${formatTime(log.time)}',
      DoseStatus.dilewati when log != null => 'Dilewati ${formatTime(log.time)}',
      DoseStatus.ditunda when log != null =>
        'Ditunda, diingatkan lagi ${formatTime(log.time.add(const Duration(minutes: 30)))}',
      DoseStatus.terlewat => 'Tidak ada jawaban',
      _ => null,
    };
  }
}

/// Hasil satu hari untuk riwayat 7 hari di dashboard keluarga.
enum DayResult { lengkap, sebagian, terlewat, kosong }

/// Kepatuhan minum obat: [taken] diminum dari [total] dosis yang sudah selesai.
class Adherence {
  const Adherence(this.taken, this.total);

  final int taken;
  final int total;

  /// `null` jika belum ada dosis yang bisa dihitung.
  int? get percent => total == 0 ? null : (taken * 100 / total).round();

  /// Contoh: "86%", atau "-" jika belum ada data.
  String get label => percent == null ? '-' : '$percent%';
}
