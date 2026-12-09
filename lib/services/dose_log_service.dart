import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/dose_log.dart';
import '../models/medication_schedule.dart';
import 'dose_log_remote.dart';
import 'medication_schedule_service.dart';

/// Menyimpan catatan minum obat pasien (fitur D4).
///
/// Dosis diambil dari jadwal obat (D2). Service ini hanya menyimpan jawaban
/// pasien per dosis (sudah, ditunda, dilewati) beserta waktunya, lalu
/// menghitung status, kepatuhan, dan riwayat 7 hari dari jawaban itu.
///
/// Jika [remote] diisi (di aplikasi: Supabase), jawaban langsung disimpan di
/// HP lalu dikirim ke server di latar belakang. Jawaban yang belum terkirim
/// (misalnya saat offline) disimpan di antrean dan dikirim ulang nanti, jadi
/// pasien tidak pernah menunggu internet saat menekan "Sudah minum".
/// Tanpa [remote] (unit test), catatan hanya disimpan di HP dan diisi demo.
class DoseLogService extends ChangeNotifier {
  DoseLogService({MedicationScheduleService? schedules, DateTime Function()? clock, this._remote})
    : _schedules = schedules ?? medicationSchedules,
      _clock = clock ?? DateTime.now;

  static const storageKey = 'dose_logs_v1';

  /// Jawaban yang belum terkirim ke server.
  static const pendingKey = 'dose_logs_pending_v1';

  /// Akun pemilik salinan catatan di HP.
  static const ownerKey = 'dose_logs_owner_v1';

  /// Riwayat yang diambil dari server. Cukup untuk riwayat 7 hari dan
  /// kepatuhan bulanan.
  static const historyDays = 35;

  /// Dosis yang belum dijawab sampai 1 jam setelah jamnya (atau 1 jam setelah
  /// ditunda) dianggap terlewat. Pengingat kedua D3 berbunyi di menit ke-30,
  /// jadi pasien masih punya 30 menit untuk menjawab.
  static const missedAfter = Duration(hours: 1);

  final MedicationScheduleService _schedules;
  final DateTime Function() _clock;

  final DoseLogRemote? _remote;

  late SharedPreferences _prefs;

  /// Kunci map adalah doseKey.
  final _logs = <String, DoseLog>{};

  /// Jawaban yang belum terkirim ke server. Kunci map adalah doseKey.
  final _pending = <String, DoseLog>{};

  /// Akun yang sedang masuk (hanya dipakai jika tersambung ke server).
  String? _ownerId;
  Future<void> Function()? _stopWatching;
  bool _sending = false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null && _remote == null) {
      _logs.addAll(_demoLogs());
      await _save();
      return;
    }
    _logs.addAll(_decode(saved));
    _pending.addAll(_decode(_prefs.getString(pendingKey)));
  }

  /// Jumlah jawaban yang belum terkirim ke server.
  int get pendingCount => _pending.length;

  // ---------------- Sinkron dengan server ----------------

  /// Dipanggil saat aplikasi dibuka, saat kembali dibuka, dan setiap kali
  /// akun berubah (lihat `main.dart`). Pola yang sama dengan jadwal obat (D2).
  Future<void> useAccount(String? userId) async {
    final remote = _remote;
    if (remote == null) return;
    if (userId == _ownerId) {
      if (userId != null) unawaited(refresh());
      return;
    }

    // Kirim dulu jawaban akun sebelumnya selagi masih bisa.
    await _send();
    await _stopWatching?.call();
    _stopWatching = null;
    _ownerId = userId;
    if (_prefs.getString(ownerKey) != userId) {
      // Catatan akun sebelumnya tidak boleh terbawa ke akun ini.
      _logs.clear();
      _pending.clear();
      await _saveAndNotify();
    }
    if (userId == null) return;

    _stopWatching = remote.watch(() => unawaited(refresh()));
    unawaited(refresh());
  }

  /// Mengirim antrean, lalu mengambil ulang catatan dari server. Jika gagal
  /// (misalnya tidak ada internet), salinan di HP tetap dipakai.
  Future<void> refresh() async {
    final remote = _remote;
    final owner = _ownerId;
    if (remote == null || owner == null) return;
    await _send();
    try {
      final since = _clock().subtract(const Duration(days: historyDays));
      final fresh = await remote.fetchSince(since);
      if (owner != _ownerId) return; // akun sudah berganti
      // Jawaban yang belum terkirim lebih baru daripada isi server.
      final merged = {for (final log in fresh) log.doseKey: log, ..._pending};
      if (_encode(merged) == _encode(_logs)) return;
      _logs
        ..clear()
        ..addAll(merged);
      await _saveAndNotify();
    } catch (error) {
      debugPrint('Catatan minum obat tidak bisa diambil dari server: $error');
    }
  }

  /// Mengirim semua jawaban di antrean. Yang gagal tetap di antrean.
  Future<void> _send() async {
    final remote = _remote;
    if (remote == null || _ownerId == null || _pending.isEmpty || _sending) return;
    _sending = true;
    final batch = Map.of(_pending);
    try {
      await remote.upsert(batch.values.toList());
      // Jawaban yang diubah lagi selama pengiriman tetap di antrean.
      batch.forEach((key, log) {
        if (identical(_pending[key], log)) _pending.remove(key);
      });
      await _save();
    } catch (error) {
      debugPrint('Catatan minum obat belum terkirim, dicoba lagi nanti: $error');
    } finally {
      _sending = false;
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
  Future<void> record(ScheduledDose dose, DoseStatus status) => _put(
    DoseLog(
      doseKey: dose.doseKey,
      patientId: dose.schedule.patientId,
      status: status,
      time: _clock(),
    ),
  );

  /// Dipanggil saat pengingat D3 tidak dijawab sampai pengingat kedua.
  /// Jawaban pasien yang sudah ada tidak ditimpa.
  Future<void> markMissed(String doseKey, String patientId) async {
    if (_logs[doseKey]?.status.isFinal ?? false) return;
    await _put(
      DoseLog(
        doseKey: doseKey,
        patientId: patientId,
        status: DoseStatus.terlewat,
        time: _clock(),
      ),
    );
  }

  /// Menyimpan di HP dulu supaya layar langsung berubah, lalu mengirim ke
  /// server tanpa ditunggu. Hanya catatan milik akun sendiri yang dikirim.
  Future<void> _put(DoseLog log) async {
    _logs[log.doseKey] = log;
    final sync = _remote != null && log.patientId == _ownerId;
    if (sync) _pending[log.doseKey] = log;
    await _saveAndNotify();
    if (sync) unawaited(_send());
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    await _prefs.setString(storageKey, _encode(_logs));
    await _prefs.setString(pendingKey, _encode(_pending));
    final owner = _ownerId;
    if (owner == null) {
      await _prefs.remove(ownerKey);
    } else {
      await _prefs.setString(ownerKey, owner);
    }
  }

  /// Urutan tetap (menurut doseKey) supaya dua isi yang sama bisa dibandingkan.
  static String _encode(Map<String, DoseLog> logs) {
    final keys = logs.keys.toList()..sort();
    return jsonEncode([for (final key in keys) logs[key]!.toJson()]);
  }

  static Map<String, DoseLog> _decode(String? saved) {
    if (saved == null) return {};
    try {
      final logs = [
        for (final item in jsonDecode(saved) as List<dynamic>)
          DoseLog.fromJson(item as Map<String, dynamic>),
      ];
      return {for (final log in logs) log.doseKey: log};
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Catatan minum obat tidak terbaca: $error');
      return {};
    }
  }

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
final doseLogs = DoseLogService(remote: SupabaseDoseLogRemote());
