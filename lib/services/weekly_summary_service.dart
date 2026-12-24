import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/health_record.dart';
import '../models/weekly_summary.dart';
import 'ai_service.dart';
import 'control_service.dart';
import 'dose_log_service.dart';
import 'health_record_service.dart';
import 'medication_schedule_service.dart';
import 'medicine_stock_service.dart';
import 'weekly_summary_remote.dart';

/// Keadaan ringkasan satu pasien untuk 7 hari terakhir.
enum SummaryStatus {
  /// Sedang dicari di HP dan di server.
  checking,

  /// AI sedang menuliskan ringkasan (beberapa detik, lebih lama saat ramai).
  generating,
  ready,

  /// Belum ada dosis yang selesai di periode itu, jadi tidak ada yang diringkas.
  noData,

  /// AI atau server gagal. [SummaryState.error] berisi pesan untuk pengguna.
  failed,
}

class SummaryState {
  const SummaryState(this.status, this.period, {this.summary, this.error});

  final SummaryStatus status;
  final WeekPeriod period;
  final WeeklySummary? summary;
  final String? error;
}

/// Menghitung angka seminggu untuk satu pasien.
typedef DigestBuilder = WeeklyDigest Function(String patientId, WeekPeriod period, DateTime now);

/// Ringkasan mingguan untuk keluarga (fitur AI-3).
///
/// Isinya 7 hari terakhir sampai kemarin ([WeekPeriod.latest]), jadi ada
/// ringkasan baru setiap hari. Urutannya:
/// 1. Cari di salinan HP, lalu di tabel `weekly_summaries`.
/// 2. Jika belum ada, ambil ulang data terbaru, hitung angka seminggu
///    ([WeeklyDigest]), lalu minta AI menuliskannya.
/// 3. Simpan di server dan di HP. HP lain (keluarga lain, atau pasien)
///    tinggal membaca, jadi AI hanya dipanggil sekali per pasien per hari.
///
/// Jika AI gagal, aplikasi lain tetap berjalan; kartu ringkasan menampilkan
/// pesan dan tombol "Coba lagi". Tidak dicoba ulang otomatis supaya kuota
/// tidak habis.
class WeeklySummaryService extends ChangeNotifier {
  WeeklySummaryService({
    AiService? ai,
    this._remote,
    DateTime Function()? clock,
    DigestBuilder? digest,
    Future<void> Function()? refreshData,
  }) : _ai = ai ?? aiService,
       _clock = clock ?? DateTime.now,
       _digest = digest ?? _digestFromServices,
       _refreshData = refreshData ?? _refreshServices;

  static const storageKey = 'weekly_summaries_v1';
  static const ownerKey = 'weekly_summaries_owner_v1';

  /// Yang terbaru disimpan di HP, cukup untuk beberapa pasien selama beberapa hari.
  static const maxSaved = 30;

  final AiService _ai;
  final WeeklySummaryRemote? _remote;
  final DateTime Function() _clock;
  final DigestBuilder _digest;
  final Future<void> Function() _refreshData;

  SharedPreferences? _prefs;
  final _saved = <String, WeeklySummary>{};
  final _states = <String, SummaryState>{};
  final _running = <String, Future<void>>{};

  Future<void> init() async {
    final prefs = _prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(storageKey);
    if (saved == null) return;
    try {
      for (final item in jsonDecode(saved) as List<dynamic>) {
        final summary = WeeklySummary.fromJson(item as Map<String, dynamic>);
        _saved[summary.key] = summary;
      }
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Ringkasan mingguan tidak terbaca: $error');
      _saved.clear();
    }
  }

  /// Ringkasan akun sebelumnya tidak boleh terlihat oleh akun lain di HP yang
  /// sama. Dipanggil setiap akun berganti (lihat `main.dart`).
  Future<void> useAccount(String? userId) async {
    final prefs = _prefs;
    if (prefs == null || prefs.getString(ownerKey) == userId) return;
    _saved.clear();
    _states.clear();
    await prefs.remove(storageKey);
    if (userId == null) {
      await prefs.remove(ownerKey);
    } else {
      await prefs.setString(ownerKey, userId);
    }
    notifyListeners();
  }

  /// Periode yang diringkas hari ini (lihat [WeekPeriod.latest]).
  WeekPeriod get currentPeriod => WeekPeriod.latest(_clock());

  /// Keadaan ringkasan 7 hari terakhir, atau null jika belum diperiksa
  /// (panggil [ensure]).
  SummaryState? stateOf(String patientId) {
    final period = currentPeriod;
    final key = summaryKey(patientId, period);
    final saved = _saved[key];
    if (saved != null) return SummaryState(SummaryStatus.ready, period, summary: saved);
    return _states[key];
  }

  /// Memastikan ringkasan 7 hari terakhir tersedia: dibaca dari HP atau
  /// server, atau dibuat sekali lewat AI. Aman dipanggil berulang kali.
  ///
  /// [patientName] hanya dipakai untuk memilih sapaan (Ibu, Bapak, ...).
  /// Nama pasien tidak pernah dikirim ke AI.
  Future<void> ensure(String patientId, String patientName) {
    final period = currentPeriod;
    final key = summaryKey(patientId, period);
    final state = stateOf(patientId);
    final running = _running[key];
    if (running != null) return running;
    // Sudah ada, atau sudah dicoba di sesi ini (gagal / tidak ada data).
    if (state != null) return Future.value();

    // Dicatat dulu sebagai "sedang berjalan" sebelum _load mulai memberi tahu
    // layar, supaya panggilan berikutnya tidak membuat ringkasan kedua.
    final future = Future<void>.microtask(() => _load(patientId, patientName, period));
    return _running[key] = future
        .catchError((Object error) {
          debugPrint('Ringkasan mingguan gagal: $error');
          _setState(
            key,
            SummaryState(SummaryStatus.failed, period, error: 'Ringkasan belum bisa dibuat. Coba lagi nanti.'),
          );
        })
        // Blok, bukan `=>`: remove() mengembalikan Future ini sendiri, dan
        // whenComplete akan menunggunya tanpa akhir.
        .whenComplete(() {
          _running.remove(key);
        });
  }

  /// Mencoba lagi setelah gagal.
  Future<void> retry(String patientId, String patientName) {
    final key = summaryKey(patientId, currentPeriod);
    if (_states[key]?.status == SummaryStatus.failed) _states.remove(key);
    return ensure(patientId, patientName);
  }

  Future<void> _load(String patientId, String patientName, WeekPeriod period) async {
    final key = summaryKey(patientId, period);
    _setState(key, SummaryState(SummaryStatus.checking, period));

    final remote = _remote;
    if (remote != null) {
      try {
        final stored = await remote.fetch(patientId, period);
        if (stored != null) {
          await _keep(stored);
          return;
        }
      } catch (error) {
        // Misalnya tabel belum dibuat. Ringkasan tetap dibuat dan disimpan di HP.
        debugPrint('Ringkasan mingguan tidak bisa dibaca dari server: $error');
      }
    }

    // Data terbaru dulu, supaya ringkasan yang disimpan permanen tidak
    // dihitung dari salinan HP yang belum diperbarui.
    try {
      await _refreshData();
    } catch (error) {
      debugPrint('Data terbaru tidak bisa diambil: $error');
    }
    final digest = _digest(patientId, period, _clock());
    if (digest.isEmpty) {
      _setState(key, SummaryState(SummaryStatus.noData, period));
      return;
    }

    _setState(key, SummaryState(SummaryStatus.generating, period));
    WeeklySummary summary;
    try {
      final result = await _ai.weeklySummary(digest, greeting: greetingFor(patientName));
      summary = WeeklySummary.fromAi(patientId: patientId, digest: digest, result: result, now: _clock());
    } on AiException catch (error) {
      _setState(key, SummaryState(SummaryStatus.failed, period, error: error.message));
      return;
    } catch (error) {
      debugPrint('Ringkasan mingguan gagal dibuat: $error');
      _setState(
        key,
        SummaryState(SummaryStatus.failed, period, error: 'Ringkasan belum bisa dibuat. Coba lagi nanti.'),
      );
      return;
    }

    if (remote != null) {
      try {
        // Jika HP lain lebih dulu menyimpan, ringkasan itu yang dipakai
        // supaya semua keluarga membaca isi yang sama.
        summary = await remote.insert(summary);
      } catch (error) {
        debugPrint('Ringkasan mingguan belum tersimpan di server: $error');
      }
    }
    await _keep(summary);
  }

  Future<void> _keep(WeeklySummary summary) async {
    _saved[summary.key] = summary;
    _states.remove(summary.key);
    if (_saved.length > maxSaved) {
      final oldest = _saved.values.toList()..sort((a, b) => a.period.start.compareTo(b.period.start));
      for (final old in oldest.take(_saved.length - maxSaved)) {
        _saved.remove(old.key);
      }
    }
    await _prefs?.setString(storageKey, jsonEncode([for (final s in _saved.values) s.toJson()]));
    notifyListeners();
  }

  void _setState(String key, SummaryState state) {
    _states[key] = state;
    notifyListeners();
  }

  static WeeklyDigest _digestFromServices(String patientId, WeekPeriod period, DateTime now) =>
      WeeklyDigest.build(
        period: period,
        dosesOn: (day) => doseLogs.dosesOn(patientId, day, now: now),
        stocks: [
          for (final summary in medicineStocks.summariesOf(patientId))
            if (summary.daysRemaining != null)
              (
                name: [summary.stock.medicineName, summary.stock.strength]
                    .where((part) => part.trim().isNotEmpty)
                    .join(' '),
                days: summary.daysRemaining!,
              ),
        ],
        complaints: [
          for (final record in healthRecords.recordsOf(patientId, type: RecordType.keluhan))
            (time: record.time, text: record.note),
        ],
        nextControl: controls.nextOf(patientId)?.date,
      );

  static Future<void> _refreshServices() async {
    await medicationSchedules.refresh();
    await Future.wait([doseLogs.refresh(), healthRecords.refresh(), controls.refresh()]);
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final weeklySummaries = WeeklySummaryService(remote: SupabaseWeeklySummaryRemote());
