import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/medication_schedule.dart';

/// Sumber data jadwal obat untuk D3 dan D5.
///
/// Ini adalah **kontrak integrasi dengan D2**. D3/D5 hanya membaca jadwal,
/// tidak membuat atau mengubah jadwal obat.
abstract class MedicationScheduleSource {
  /// Semua jadwal dari semua pasien. Dipakai D3 saat menjadwalkan notifikasi.
  List<MedicationSchedule> get allSchedules;

  /// Jadwal milik satu pasien. Dipakai D5 untuk menghitung konsumsi harian.
  List<MedicationSchedule> schedulesFor(String patientId);
}

/// Adapter sementara selama fitur D2 (Muhammad) belum tersedia.
///
/// Data disimpan di SharedPreferences dengan key yang jelas berbeda dari
/// key D2 nanti. Saat D2 sudah jadi, buat kelas baru yang mengimplementasikan
/// [MedicationScheduleSource] dan baca data dari service D2.
class LocalMedicationScheduleAdapter extends ChangeNotifier
    implements MedicationScheduleSource {
  static const storageKey = 'medication_schedule_adapter_v1';

  late SharedPreferences _prefs;
  List<MedicationSchedule> _schedules = [];
  bool _initialized = false;

  bool get isInitialized => _initialized;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null) {
      _schedules = _demoSchedules();
      await _save();
    } else {
      _schedules = [
        for (final item in jsonDecode(saved) as List<dynamic>)
          MedicationSchedule.fromJson(item as Map<String, dynamic>),
      ];
    }
    _initialized = true;
  }

  @override
  List<MedicationSchedule> get allSchedules => List.unmodifiable(_schedules);

  @override
  List<MedicationSchedule> schedulesFor(String patientId) => _schedules
      .where((schedule) => schedule.patientId == patientId)
      .toList(growable: false);

  /// Mengganti seluruh data adapter.
  ///
  /// Boleh dipakai saat menghubungkan D2: D2 tetap pemilik data, lalu
  /// meneruskan salinannya ke adapter ini agar D3/D5 ikut memperbarui
  /// perhitungan dan notifikasi.
  Future<void> replaceAll(List<MedicationSchedule> schedules) async {
    _schedules = List.of(schedules);
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    await _prefs.setString(
      storageKey,
      jsonEncode([for (final schedule in _schedules) schedule.toJson()]),
    );
  }

  /// Data contoh agar fitur bisa langsung dicoba sebelum D2 selesai.
  List<MedicationSchedule> _demoSchedules() {
    final today = DateTime.now();
    return [
      MedicationSchedule(
        id: 'sch-siti-amlo',
        patientId: 'siti',
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipin',
        strength: '5 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(7, 0)],
        startDate: today.subtract(const Duration(days: 30)),
        endDate: today.add(const Duration(days: 60)),
        instruction: 'Sesudah makan',
      ),
      MedicationSchedule(
        id: 'sch-siti-metformin',
        patientId: 'siti',
        medicineId: 'med-metformin',
        medicineName: 'Metformin',
        strength: '500 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(7, 0), MedicationTime(19, 0)],
        startDate: today.subtract(const Duration(days: 30)),
        endDate: today.add(const Duration(days: 60)),
        instruction: 'Sesudah makan',
      ),
      MedicationSchedule(
        id: 'sch-budi-glimepirid',
        patientId: 'budi',
        medicineId: 'med-glimepirid',
        medicineName: 'Glimepirid',
        strength: '2 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(8, 0)],
        startDate: today.subtract(const Duration(days: 14)),
        endDate: today.add(const Duration(days: 30)),
        instruction: 'Sebelum makan pagi',
      ),
    ];
  }
}

/// Satu objek yang dipakai bersama oleh layar dan service.
final medicationSchedules = LocalMedicationScheduleAdapter();
