import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/dose_log.dart';
import '../models/medication_schedule.dart';
import 'medication_schedule_service.dart';

/// Menyimpan catatan minum obat pasien (fitur D4).
///
/// Dosis diambil dari jadwal obat (D2). Service ini hanya menyimpan jawaban
/// pasien per dosis (sudah, ditunda, dilewati) beserta waktunya, lalu
/// menghitung status, kepatuhan, dan riwayat 7 hari dari jawaban itu.
///
/// Sementara disimpan di HP memakai shared_preferences, sama seperti fitur
/// lain. Nanti bisa diganti Supabase tanpa mengubah layar.
class DoseLogService extends ChangeNotifier {
  DoseLogService({MedicationScheduleService? schedules, DateTime Function()? clock})
    : _schedules = schedules ?? medicationSchedules,
      _clock = clock ?? DateTime.now;

  static const storageKey = 'dose_logs_v1';

  /// Dosis yang belum dijawab sampai 1 jam setelah jamnya (atau 1 jam setelah
  /// ditunda) dianggap terlewat. Pengingat kedua D3 berbunyi di menit ke-30,
  /// jadi pasien masih punya 30 menit untuk menjawab.
  static const missedAfter = Duration(hours: 1);

  final MedicationScheduleService _schedules;
  final DateTime Function() _clock;

  late SharedPreferences _prefs;

  /// Kunci map adalah doseKey.
  final _logs = <String, DoseLog>{};

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null) {
      _logs.addAll(_demoLogs());
      await _save();
      return;
    }
    try {
      for (final item in jsonDecode(saved) as List<dynamic>) {
        final log = DoseLog.fromJson(item as Map<String, dynamic>);
        _logs[log.doseKey] = log;
      }
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Catatan minum obat tidak terbaca: $error');
    }
  }

  // ---------------- Membaca ----------------

  DoseLog? logOf(String doseKey) => _logs[doseKey];

  /// Status satu dosis saat ini.
  DoseStatus statusOf(ScheduledDose dose, {DateTime? now}) {
    final log = _logs[dose.doseKey];
    if (log != null && log.status.isFinal) return log.status;

    // Belum dijawab atau baru ditunda: terlewat jika sudah lewat batas waktu.
    // Jika ditunda setelah jamnya, batas waktu dihitung dari saat ditunda.
    var askedAt = dose.time;
    if (log != null && log.time.isAfter(askedAt)) askedAt = log.time;
    if ((now ?? _clock()).isAfter(askedAt.add(missedAfter))) return DoseStatus.terlewat;
    return log?.status ?? DoseStatus.belum;
  }

  /// Semua dosis pasien pada [date] beserta statusnya, urut jam.
  List<Dose> dosesOn(String patientId, DateTime date, {DateTime? now}) => [
    for (final dose in _schedules.dosesOn(patientId, date))
      Dose(
        dose,
        status: statusOf(dose, now: now),
        log: _logs[dose.doseKey],
      ),
  ];

  /// Kepatuhan beberapa hari terakhir (termasuk hari ini).
  ///
  /// Hanya dosis yang sudah selesai yang dihitung, jadi obat yang jamnya
  /// belum tiba tidak menurunkan angka kepatuhan.
  Adherence adherenceOf(String patientId, {int days = 7, DateTime? now}) {
    final current = now ?? _clock();
    var taken = 0;
    var total = 0;
    for (var i = 0; i < days; i++) {
      final day = DateTime(current.year, current.month, current.day - i);
      for (final dose in dosesOn(patientId, day, now: current)) {
        if (!dose.status.isFinal) continue;
        total++;
        if (dose.status == DoseStatus.sudah) taken++;
      }
    }
    return Adherence(taken, total);
  }

  /// Ringkasan satu hari: semua diminum, sebagian, terlewat semua, atau
  /// belum ada dosis yang selesai.
  DayResult dayResultOf(String patientId, DateTime date, {DateTime? now}) {
    final done = dosesOn(patientId, date, now: now).where((dose) => dose.status.isFinal).toList();
    if (done.isEmpty) return DayResult.kosong;
    final taken = done.where((dose) => dose.status == DoseStatus.sudah).length;
    if (taken == done.length) return DayResult.lengkap;
    if (taken == 0) return DayResult.terlewat;
    return DayResult.sebagian;
  }

  // ---------------- Menyimpan ----------------

  /// Mencatat jawaban pasien (sudah, ditunda, atau dilewati) dengan waktu sekarang.
  Future<void> record(ScheduledDose dose, DoseStatus status) async {
    _logs[dose.doseKey] = DoseLog(
      doseKey: dose.doseKey,
      patientId: dose.schedule.patientId,
      status: status,
      time: _clock(),
    );
    await _saveAndNotify();
  }

  /// Dipanggil saat pengingat D3 tidak dijawab sampai pengingat kedua.
  /// Jawaban pasien yang sudah ada tidak ditimpa.
  Future<void> markMissed(String doseKey, String patientId) async {
    if (_logs[doseKey]?.status.isFinal ?? false) return;
    _logs[doseKey] = DoseLog(
      doseKey: doseKey,
      patientId: patientId,
      status: DoseStatus.terlewat,
      time: _clock(),
    );
    await _saveAndNotify();
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  Future<void> _save() =>
      _prefs.setString(storageKey, jsonEncode([for (final log in _logs.values) log.toJson()]));

  // ---------------- Data demo ----------------

  /// Riwayat contoh 7 hari supaya dashboard keluarga langsung berisi.
  /// Sebagian dosis sengaja dibiarkan tanpa jawaban (terlewat) atau dilewati.
  Map<String, DoseLog> _demoLogs() {
    final now = _clock();
    final logs = <String, DoseLog>{};
    var count = 0;
    for (var i = 6; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day - i);
      for (final patientId in [DemoIds.siti, DemoIds.budi]) {
        for (final dose in _schedules.dosesOn(patientId, day)) {
          // Dosis yang jamnya belum lewat dibiarkan untuk dijawab sendiri.
          if (dose.time.add(missedAfter).isAfter(now)) continue;
          count++;
          if (count % 7 == 0) continue;
          logs[dose.doseKey] = DoseLog(
            doseKey: dose.doseKey,
            patientId: patientId,
            status: count % 10 == 0 ? DoseStatus.dilewati : DoseStatus.sudah,
            time: dose.time.add(Duration(minutes: 2 + count % 9)),
          );
        }
      }
    }
    return logs;
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final doseLogs = DoseLogService();
