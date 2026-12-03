import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/dose_record.dart';
import '../models/medication_schedule.dart';
import '../utils.dart';
import 'medication_reminder_service.dart';
import 'medication_schedule_service.dart';
import 'medication_schedule_source.dart';
import 'medicine_stock_service.dart';

/// Hasil satu aksi pencatatan.
enum DoseActionStatus {
  /// Berhasil dicatat.
  saved,

  /// Dosis sudah punya status yang membuat aksi ini tidak berlaku.
  rejected,

  /// Jam minumnya belum tiba, jadi belum bisa ditunda atau dilewati.
  tooEarly,

  /// Batas penundaan sudah habis.
  postponeLimit,
}

class DoseActionResult {
  const DoseActionResult(
    this.status, {
    this.record,
    this.stockStatus,
    this.reminderScheduled = false,
  });

  final DoseActionStatus status;
  final DoseRecord? record;

  /// Hasil pengurangan stok (hanya untuk "Sudah minum").
  final StockConsumptionStatus? stockStatus;

  /// True jika notifikasi tunda berhasil dipasang (hanya untuk "Tunda").
  final bool reminderScheduled;

  bool get isSaved => status == DoseActionStatus.saved;
}

/// Service catat minum (fitur D4).
///
/// Pemilik data status minum. Setelah mencatat, service ini memberi tahu D3
/// (batalkan atau tunda pengingat) dan D5 (kurangi stok). Tidak memakai AI.
class DoseLogService extends ChangeNotifier {
  DoseLogService({
    MedicationScheduleSource? scheduleSource,
    MedicationReminderService? reminderService,
    MedicineStockService? stockService,
    DateTime Function()? clock,
    this.postponeDelay = const Duration(minutes: 30),
    this.answerWindow = const Duration(minutes: 60),
    this.maxPostpones = 3,
  }) : _scheduleSource = scheduleSource ?? medicationSchedules,
       _reminders = reminderService ?? medicationReminders,
       _stocks = stockService ?? medicineStocks,
       _clock = clock ?? DateTime.now;

  static const storageKey = 'dose_log_v1';

  /// Riwayat yang lebih lama dari ini dibuang agar penyimpanan tidak membesar.
  static const keepDays = 180;

  /// Pemeriksaan dosis terlewat tidak menengok lebih jauh dari ini.
  static const sweepDays = 30;

  final MedicationScheduleSource _scheduleSource;
  final MedicationReminderService _reminders;
  final MedicineStockService _stocks;
  final DateTime Function() _clock;

  final Duration postponeDelay;

  /// Lama menunggu jawaban sejak jam minum (atau sejak waktu tunda) sebelum
  /// dosis ditandai terlewat. 60 menit = pengingat kedua (+30) ditambah 30
  /// menit untuk menjawabnya.
  final Duration answerWindow;

  final int maxPostpones;

  late SharedPreferences _prefs;
  final Map<String, DoseRecord> _records = {};

  /// Sejak kapan setiap susunan jadwal mulai dipantau. Mencegah jam yang sudah
  /// lewat sebelum jadwal dibuat/diubah dianggap terlewat.
  Map<String, DateTime> _watchedSince = {};
  bool _initialized = false;
  Timer? _timer;

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    _load();
    _initialized = true;
    await _retryPendingStock();
    await sweep();
  }

  /// Memeriksa dosis terlewat secara berkala selama aplikasi terbuka.
  void startAutoCheck([Duration every = const Duration(minutes: 1)]) {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) async {
      await sweep();
      // Layar dibangun ulang supaya tombol Tunda/Lewati aktif saat jamnya tiba.
      notifyListeners();
    });
  }

  // ---------------- Membaca ----------------

  DoseRecord? recordFor(String doseKey) => _records[doseKey];

  DoseStatus statusOf(String doseKey) =>
      _records[doseKey]?.status ?? DoseStatus.belum;

  /// Catatan satu pasien, jam minum terbaru di atas.
  List<DoseRecord> recordsOf(String patientId) =>
      _records.values.where((record) => record.patientId == patientId).toList()
        ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));

  List<DoseRecord> recordsOn(String patientId, DateTime date) =>
      recordsOf(patientId)
          .where((record) => dateOnly(record.scheduledAt) == dateOnly(date))
          .toList();

  AdherenceSummary summaryOn(String patientId, DateTime date) =>
      _summarize(recordsOn(patientId, date));

  /// Kepatuhan [days] hari terakhir, termasuk hari ini.
  AdherenceSummary adherenceOf(String patientId, {int days = 7}) {
    final today = dateOnly(_clock());
    final first = DateTime(today.year, today.month, today.day - (days - 1));
    return _summarize(
      recordsOf(patientId).where((record) {
        final day = dateOnly(record.scheduledAt);
        return !day.isBefore(first) && !day.isAfter(today);
      }),
    );
  }

  /// Apakah jam minum dosis ini sudah tiba.
  bool isDue(ScheduledDose dose) => !dose.time.isAfter(_clock());

  bool canPostpone(ScheduledDose dose) {
    final record = _records[dose.doseKey];
    if (!isDue(dose)) return false;
    if (record == null) return true;
    return record.status == DoseStatus.ditunda &&
        record.postponeCount < maxPostpones;
  }

  // ---------------- Aksi pasien ----------------

  /// "Sudah minum": dicatat, pengingat dibatalkan, stok berkurang satu kali.
  ///
  /// Dosis yang sebelumnya ditunda, dilewati, atau terlewat boleh dikoreksi
  /// menjadi sudah.
  Future<DoseActionResult> markTaken(
    ScheduledDose dose, {
    DoseSource source = DoseSource.tombol,
    String note = '',
  }) async {
    final previous = _records[dose.doseKey];
    if (previous?.status == DoseStatus.sudah) {
      return DoseActionResult(DoseActionStatus.rejected, record: previous);
    }

    // Catatan dimasukkan sebelum await pertama, jadi tekan dua kali cepat
    // tidak diproses dua kali.
    final record = _recordFrom(
      dose,
      DoseStatus.sudah,
      source: source,
      note: note,
      stockPending: true,
    );
    _records[record.doseKey] = record;
    await _saveAndNotify();

    await _closeReminders(record.doseKey);
    final stockStatus = await _consumeStock(record);

    return DoseActionResult(
      DoseActionStatus.saved,
      record: _records[record.doseKey],
      stockStatus: stockStatus,
    );
  }

  /// "Tunda": diingatkan lagi setelah [delay] (bawaan 30 menit).
  Future<DoseActionResult> postpone(
    ScheduledDose dose, {
    Duration? delay,
    DoseSource source = DoseSource.tombol,
    String note = '',
  }) async {
    final previous = _records[dose.doseKey];
    if (previous != null && previous.status != DoseStatus.ditunda) {
      return DoseActionResult(DoseActionStatus.rejected, record: previous);
    }
    if (!isDue(dose)) return const DoseActionResult(DoseActionStatus.tooEarly);
    final count = previous?.postponeCount ?? 0;
    if (count >= maxPostpones) {
      return DoseActionResult(DoseActionStatus.postponeLimit, record: previous);
    }

    final wait = delay ?? postponeDelay;
    final record = _recordFrom(
      dose,
      DoseStatus.ditunda,
      source: source,
      note: note,
      postponedUntil: _clock().add(wait),
      postponeCount: count + 1,
    );
    _records[record.doseKey] = record;
    await _saveAndNotify();

    var scheduled = false;
    try {
      scheduled = await _reminders.postponeDose(
        patientId: record.patientId,
        medicineId: record.medicineId,
        scheduledAt: record.scheduledAt,
        delay: wait,
      );
    } catch (error) {
      // Catatan tetap tersimpan walaupun notifikasi gagal.
      debugPrint('Pengingat tunda gagal dipasang: $error');
    }

    return DoseActionResult(
      DoseActionStatus.saved,
      record: record,
      reminderScheduled: scheduled,
    );
  }

  /// "Lewati": pasien tidak meminum dosis ini. Stok tidak berkurang.
  Future<DoseActionResult> skip(
    ScheduledDose dose, {
    DoseSource source = DoseSource.tombol,
    String note = '',
  }) async {
    final previous = _records[dose.doseKey];
    if (previous?.status == DoseStatus.sudah ||
        previous?.status == DoseStatus.dilewati) {
      return DoseActionResult(DoseActionStatus.rejected, record: previous);
    }
    if (!isDue(dose)) return const DoseActionResult(DoseActionStatus.tooEarly);

    final record = _recordFrom(
      dose,
      DoseStatus.dilewati,
      source: source,
      note: note,
      postponeCount: previous?.postponeCount ?? 0,
    );
    _records[record.doseKey] = record;
    await _saveAndNotify();
    await _closeReminders(record.doseKey);

    return DoseActionResult(DoseActionStatus.saved, record: record);
  }

  // ---------------- Dosis terlewat ----------------

  /// Menandai dosis yang tidak dijawab sampai batas waktu sebagai terlewat.
  ///
  /// Dihitung dari jadwal dan jam, jadi tetap jalan walaupun notifikasi tidak
  /// didukung (web) atau tidak diizinkan. Mengembalikan catatan yang baru
  /// dibuat; nanti bisa dipakai untuk mengabari keluarga.
  Future<List<DoseRecord>> sweep() async {
    if (!_initialized) return const [];
    final now = _clock();
    final earliest = DateTime(now.year, now.month, now.day - sweepDays);
    final watched = <String, DateTime>{};
    final missed = <DoseRecord>[];

    for (final schedule in _scheduleSource.allSchedules) {
      final signature = _signatureOf(schedule);
      final since = _watchedSince[signature] ?? now;
      watched[signature] = since;

      final from = since.isAfter(earliest) ? since : earliest;
      for (final time in schedule.occurrencesBetween(from, now)) {
        final dose = ScheduledDose(schedule: schedule, time: time);
        final record = _records[dose.doseKey];
        if (record != null && record.status != DoseStatus.ditunda) continue;
        final start = record?.postponedUntil ?? time;
        if (now.isBefore(start.add(answerWindow))) continue;
        missed.add(_missedFrom(dose, record));
      }
    }

    // Dosis yang ditunda sebelum jadwalnya mulai dipantau (atau jadwalnya
    // sudah diubah/dihapus) tetap harus berakhir tercatat.
    final handled = {for (final record in missed) record.doseKey};
    for (final record in _records.values) {
      final until = record.postponedUntil;
      if (record.status != DoseStatus.ditunda || until == null) continue;
      if (handled.contains(record.doseKey)) continue;
      if (now.isBefore(until.add(answerWindow))) continue;
      missed.add(_asMissed(record));
    }

    final watchChanged = !mapEquals(watched, _watchedSince);
    _watchedSince = watched;
    for (final record in missed) {
      _records[record.doseKey] = record;
    }

    if (missed.isNotEmpty) {
      await _saveAndNotify();
      for (final record in missed) {
        await _closeReminders(record.doseKey);
      }
    } else if (watchChanged) {
      await _save();
    }
    await _acknowledgeResolved();
    return missed;
  }

  // ---------------- Bantuan internal ----------------

  static String _signatureOf(MedicationSchedule schedule) =>
      '${schedule.id}|${schedule.timesLabel}|'
      '${dateOnly(schedule.startDate).toIso8601String()}';

  DoseRecord _recordFrom(
    ScheduledDose dose,
    DoseStatus status, {
    required DoseSource source,
    String note = '',
    DateTime? postponedUntil,
    int? postponeCount,
    bool stockPending = false,
  }) {
    final schedule = dose.schedule;
    return DoseRecord(
      doseKey: dose.doseKey,
      patientId: schedule.patientId,
      scheduleId: schedule.id,
      medicineId: schedule.medicineId,
      medicineName: schedule.medicineName,
      strength: schedule.strength,
      doseAmount: schedule.doseAmount,
      doseUnit: schedule.doseUnit,
      scheduledAt: dose.time,
      status: status,
      recordedAt: _clock(),
      source: source,
      postponedUntil: postponedUntil,
      postponeCount:
          postponeCount ?? _records[dose.doseKey]?.postponeCount ?? 0,
      note: note.trim(),
      stockPending: stockPending,
    );
  }

  DoseRecord _missedFrom(ScheduledDose dose, DoseRecord? previous) =>
      previous != null
      ? _asMissed(previous)
      : _recordFrom(dose, DoseStatus.terlewat, source: DoseSource.otomatis);

  DoseRecord _asMissed(DoseRecord record) => DoseRecord(
    doseKey: record.doseKey,
    patientId: record.patientId,
    scheduleId: record.scheduleId,
    medicineId: record.medicineId,
    medicineName: record.medicineName,
    strength: record.strength,
    doseAmount: record.doseAmount,
    doseUnit: record.doseUnit,
    scheduledAt: record.scheduledAt,
    status: DoseStatus.terlewat,
    recordedAt: _clock(),
    source: DoseSource.otomatis,
    postponeCount: record.postponeCount,
    note: record.note,
  );

  Future<void> _closeReminders(String doseKey) async {
    try {
      await _reminders.cancelDoseKey(doseKey);
      await _reminders.acknowledgeUnanswered(doseKey);
    } catch (error) {
      debugPrint('Pengingat dosis $doseKey gagal dibatalkan: $error');
    }
  }

  /// Membersihkan event "belum dijawab" dari D3 yang dosisnya sudah selesai.
  Future<void> _acknowledgeResolved() async {
    try {
      for (final event in _reminders.unansweredDoses) {
        final status = statusOf(event.doseKey);
        if (status == DoseStatus.belum || status == DoseStatus.ditunda) {
          continue;
        }
        await _reminders.acknowledgeUnanswered(event.doseKey);
      }
    } catch (error) {
      debugPrint('Event pengingat gagal dibersihkan: $error');
    }
  }

  Future<StockConsumptionStatus?> _consumeStock(DoseRecord record) async {
    try {
      final result = await _stocks.consumeForTakenDose(
        patientId: record.patientId,
        medicineId: record.medicineId,
        doseRecordId: record.doseKey,
        amount: record.doseAmount,
        takenAt: record.recordedAt,
      );
      _records[record.doseKey] = record.copyWith(stockPending: false);
      await _save();
      return result.status;
    } catch (error) {
      debugPrint('Stok belum bisa dikurangi: $error');
      return null;
    }
  }

  Future<void> _retryPendingStock() async {
    final pending = _records.values.where((r) => r.stockPending).toList();
    for (final record in pending) {
      await _consumeStock(record);
    }
  }

  static AdherenceSummary _summarize(Iterable<DoseRecord> records) {
    var taken = 0, skipped = 0, missed = 0;
    for (final record in records) {
      if (record.status == DoseStatus.sudah) taken++;
      if (record.status == DoseStatus.dilewati) skipped++;
      if (record.status == DoseStatus.terlewat) missed++;
    }
    return AdherenceSummary(taken: taken, skipped: skipped, missed: missed);
  }

  void _load() {
    final saved = _prefs.getString(storageKey);
    if (saved == null) return;
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      for (final item in data['records'] as List<dynamic>) {
        final record = DoseRecord.fromJson(item as Map<String, dynamic>);
        _records[record.doseKey] = record;
      }
      _watchedSince = {
        for (final entry
            in (data['watchedSince'] as Map<String, dynamic>).entries)
          entry.key: DateTime.parse(entry.value as String),
      };
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Catatan minum tidak terbaca: $error');
      _records.clear();
      _watchedSince = {};
    }
  }

  Future<void> _save() async {
    final now = _clock();
    final oldest = DateTime(now.year, now.month, now.day - keepDays);
    _records.removeWhere((_, record) => record.scheduledAt.isBefore(oldest));
    await _prefs.setString(
      storageKey,
      jsonEncode({
        'records': [for (final record in _records.values) record.toJson()],
        'watchedSince': {
          for (final entry in _watchedSince.entries)
            entry.key: entry.value.toIso8601String(),
        },
      }),
    );
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Satu objek yang dipakai bersama oleh main dan layar.
final doseLogs = DoseLogService();
