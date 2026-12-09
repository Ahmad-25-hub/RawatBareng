import '../models/medication_schedule.dart';

/// Sumber data jadwal obat untuk D3 dan D5.
///
/// Ini adalah **kontrak integrasi dengan D2**. D3/D5 hanya membaca jadwal,
/// tidak membuat atau mengubah jadwal obat. Implementasi aslinya adalah
/// `MedicationScheduleService` (D2) di `medication_schedule_service.dart`.
/// Unit test boleh memakai implementasi palsu.
abstract class MedicationScheduleSource {
  /// Semua jadwal yang pengingatnya dipasang di HP ini (milik akun yang
  /// sedang masuk). Dipakai D3 saat menjadwalkan notifikasi.
  List<MedicationSchedule> get allSchedules;

  /// Jadwal milik satu pasien. Dipakai D5 untuk menghitung konsumsi harian.
  List<MedicationSchedule> schedulesFor(String patientId);
}
