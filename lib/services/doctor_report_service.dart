import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/control_visit.dart';
import '../models/doctor_report.dart';
import '../utils.dart';
import 'ai_service.dart';
import 'control_service.dart';
import 'doctor_report_remote.dart';
import 'dose_log_service.dart';
import 'health_record_service.dart';
import 'medication_schedule_service.dart';

/// Keadaan laporan untuk satu jadwal kontrol.
enum ReportStatus {
  /// Sedang dicari di HP dan di server.
  checking,

  /// AI sedang menyusun laporan (beberapa detik, lebih lama saat ramai).
  generating,
  ready,

  /// Tidak ada catatan sejak kontrol terakhir yang bisa dilaporkan.
  noData,

  /// AI atau server gagal. [ReportState.error] berisi pesan untuk pengguna,
  /// dan [ReportState.fallback] laporan tanpa AI.
  failed,
}

class ReportState {
  const ReportState(this.status, {this.report, this.error, this.fallback});

  final ReportStatus status;
  final DoctorReport? report;
  final String? error;
  final DoctorReport? fallback;
}

/// Mengumpulkan data sejak kontrol terakhir untuk [visit].
typedef ReportDataBuilder =
    DoctorReportData Function(ControlVisit visit, List<DoctorQuestion> questions, DateTime now);

/// Laporan satu halaman untuk dokter (fitur AI-4).
///
/// Dokumen konsep: "H-3 sebelum kontrol, aplikasi menyiapkan laporan satu
/// halaman. Isinya: tingkat kepatuhan, tren tensi atau gula darah, daftar
/// keluhan, dan pertanyaan untuk dokter." Rencana AI: laporan disimpan di
/// Supabase, tidak dibuat ulang setiap kali dibuka.
///
/// Urutannya sama seperti ringkasan mingguan (AI-3): cari di HP, lalu di
/// server; jika belum ada, ambil data terbaru, hitung angkanya, minta AI
/// menuliskannya, lalu simpan. Jika AI gagal, pasien tetap mendapat laporan
/// tanpa AI dari data yang sama.
///
/// Pasien dan keluarga juga bisa menambahkan pertanyaan untuk dokter.
class DoctorReportService extends ChangeNotifier {
  DoctorReportService({
    AiService? ai,
    this._remote,
    DateTime Function()? clock,
    ReportDataBuilder? data,
    Future<void> Function()? refreshData,
  }) : _ai = ai ?? aiService,
       _clock = clock ?? DateTime.now,
       _data = data ?? _dataFromServices,
       _refreshData = refreshData ?? _refreshServices;

  static const storageKey = 'doctor_reports_v1';
  static const questionsKey = 'doctor_questions_v1';
  static const ownerKey = 'doctor_reports_owner_v1';

  /// Laporan disiapkan otomatis mulai H-3 sebelum kontrol.
  static const prepareDays = 3;

  static const maxSaved = 20;

  static const offlineMessage = 'Belum tersimpan. Periksa koneksi internet lalu coba lagi.';
  static const _generalError = 'Laporan belum bisa dibuat. Coba lagi nanti.';

  final AiService _ai;
  final DoctorReportRemote? _remote;
  final DateTime Function() _clock;
  final ReportDataBuilder _data;
  final Future<void> Function() _refreshData;

  SharedPreferences? _prefs;
  String? _ownerId;
  final _saved = <String, DoctorReport>{};
  final _questions = <String, List<DoctorQuestion>>{};
  final _states = <String, ReportState>{};
  final _running = <String, Future<void>>{};
  final _updating = <String>{};

  Future<void> init() async {
    final prefs = _prefs = await SharedPreferences.getInstance();
    _ownerId = prefs.getString(ownerKey);
    try {
      for (final item in jsonDecode(prefs.getString(storageKey) ?? '[]') as List<dynamic>) {
        final report = DoctorReport.fromJson(item as Map<String, dynamic>);
        _saved[report.controlId] = report;
      }
      for (final item in jsonDecode(prefs.getString(questionsKey) ?? '[]') as List<dynamic>) {
        final question = DoctorQuestion.fromJson(item as Map<String, dynamic>);
        (_questions[question.controlId] ??= []).add(question);
      }
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Laporan dokter tidak terbaca: $error');
      _saved.clear();
      _questions.clear();
    }
  }

  /// Laporan akun sebelumnya tidak boleh terlihat oleh akun lain di HP yang
  /// sama. Dipanggil setiap akun berganti (lihat `main.dart`).
  Future<void> useAccount(String? userId) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (prefs.getString(ownerKey) == userId) {
      _ownerId = userId;
      return;
    }
    _ownerId = userId;
    _saved.clear();
    _questions.clear();
    _states.clear();
    await prefs.remove(storageKey);
    await prefs.remove(questionsKey);
    if (userId == null) {
      await prefs.remove(ownerKey);
    } else {
      await prefs.setString(ownerKey, userId);
    }
    notifyListeners();
  }

  // ---------------- Laporan ----------------

  /// Mulai tanggal ini laporan disiapkan otomatis (H-3).
  DateTime prepareDateOf(ControlVisit visit) =>
      DateTime(visit.date.year, visit.date.month, visit.date.day - prepareDays);

  /// Kontrol ini sudah H-3 atau lebih dekat, dan belum lewat.
  bool isDue(ControlVisit visit) {
    final days = dateOnly(visit.date).difference(dateOnly(_clock())).inDays;
    return !visit.done && days >= 0 && days <= prepareDays;
  }

  /// Keadaan laporan untuk [controlId], atau null jika belum diperiksa.
  ReportState? stateOf(String controlId) {
    final saved = _saved[controlId];
    if (saved != null) return ReportState(ReportStatus.ready, report: saved);
    return _states[controlId];
  }

  /// Laporan sedang dibuat ulang dengan catatan terbaru.
  bool isUpdating(String controlId) => _updating.contains(controlId);

  /// Memastikan laporan untuk [visit] tersedia: dibaca dari HP atau server,
  /// atau dibuat sekali lewat AI. Aman dipanggil berulang kali.
  Future<void> ensure(ControlVisit visit) {
    final key = visit.id;
    final running = _running[key];
    if (running != null) return running;
    // Sudah ada, atau sudah dicoba di sesi ini (gagal / tidak ada data).
    if (stateOf(key) != null) return Future.value();

    // Dicatat dulu sebagai "sedang berjalan" sebelum _load mulai memberi tahu
    // layar, supaya panggilan berikutnya tidak membuat laporan kedua.
    final future = Future<void>.microtask(() => _load(visit));
    return _running[key] = future
        .catchError((Object error) {
          debugPrint('Laporan dokter gagal: $error');
          _setState(key, const ReportState(ReportStatus.failed, error: _generalError));
        })
        // Blok, bukan `=>`: remove() mengembalikan Future ini sendiri.
        .whenComplete(() {
          _running.remove(key);
        });
  }

  /// Mencoba lagi setelah gagal atau setelah belum ada data.
  Future<void> retry(ControlVisit visit) {
    final status = _states[visit.id]?.status;
    if (status == ReportStatus.failed || status == ReportStatus.noData) _states.remove(visit.id);
    return ensure(visit);
  }

  /// Membuat ulang laporan dengan catatan terbaru. Laporan lama tetap
  /// dipakai sampai yang baru jadi. Mengembalikan pesan galat, atau null.
  Future<String?> regenerate(ControlVisit visit) async {
    final key = visit.id;
    if (_running.containsKey(key) || _updating.contains(key)) return null;
    _updating.add(key);
    notifyListeners();
    try {
      await _refresh(visit);
      final data = _data(visit, questionsOf(key), _clock());
      if (data.isEmpty) return 'Belum ada catatan sejak kontrol terakhir.';
      var report = await _generate(visit, data);
      final remote = _remote;
      if (remote != null) {
        try {
          report = await remote.replaceReport(report);
        } catch (error) {
          debugPrint('Laporan dokter belum tersimpan di server: $error');
        }
      }
      await _keep(report);
      return null;
    } on AiException catch (error) {
      return error.message;
    } catch (error) {
      debugPrint('Laporan dokter gagal dibuat ulang: $error');
      return _generalError;
    } finally {
      _updating.remove(key);
      notifyListeners();
    }
  }

  Future<void> _load(ControlVisit visit) async {
    final key = visit.id;
    _setState(key, const ReportState(ReportStatus.checking));

    final remote = _remote;
    if (remote != null) {
      try {
        final stored = await remote.fetchReport(key);
        if (stored != null) {
          await _keep(stored);
          unawaited(loadQuestions(key));
          return;
        }
      } catch (error) {
        // Misalnya tabel belum dibuat. Laporan tetap dibuat dan disimpan di HP.
        debugPrint('Laporan dokter tidak bisa dibaca dari server: $error');
      }
    }

    // Data terbaru dulu, supaya laporan yang disimpan tidak dihitung dari
    // salinan HP yang belum diperbarui.
    await _refresh(visit);
    final data = _data(visit, questionsOf(key), _clock());
    if (data.isEmpty) {
      _setState(key, const ReportState(ReportStatus.noData));
      return;
    }

    _setState(key, const ReportState(ReportStatus.generating));
    DoctorReport report;
    try {
      report = await _generate(visit, data);
    } on AiException catch (error) {
      _setState(key, ReportState(ReportStatus.failed, error: error.message, fallback: _withoutAi(visit, data)));
      return;
    } catch (error) {
      debugPrint('Laporan dokter gagal dibuat: $error');
      _setState(key, ReportState(ReportStatus.failed, error: _generalError, fallback: _withoutAi(visit, data)));
      return;
    }

    if (remote != null) {
      try {
        // Jika HP lain lebih dulu menyimpan, laporan itu yang dipakai supaya
        // pasien dan keluarga membaca isi yang sama.
        report = await remote.insertReport(report);
      } catch (error) {
        debugPrint('Laporan dokter belum tersimpan di server: $error');
      }
    }
    await _keep(report);
  }

  Future<DoctorReport> _generate(ControlVisit visit, DoctorReportData data) async {
    final result = await _ai.doctorReport(data);
    return DoctorReport.fromAi(
      controlId: visit.id,
      patientId: visit.patientId,
      data: data,
      result: result,
      now: _clock(),
    );
  }

  DoctorReport _withoutAi(ControlVisit visit, DoctorReportData data) =>
      DoctorReport.withoutAi(controlId: visit.id, patientId: visit.patientId, data: data, now: _clock());

  Future<void> _refresh(ControlVisit visit) async {
    try {
      await Future.wait([_refreshData(), loadQuestions(visit.id)]);
    } catch (error) {
      debugPrint('Data terbaru tidak bisa diambil: $error');
    }
  }

  Future<void> _keep(DoctorReport report) async {
    _saved[report.controlId] = report;
    _states.remove(report.controlId);
    if (_saved.length > maxSaved) {
      final oldest = _saved.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      for (final old in oldest.take(_saved.length - maxSaved)) {
        _saved.remove(old.controlId);
      }
    }
    await _prefs?.setString(storageKey, jsonEncode([for (final r in _saved.values) r.toJson()]));
    notifyListeners();
  }

  void _setState(String key, ReportState state) {
    _states[key] = state;
    notifyListeners();
  }

  // ---------------- Pertanyaan untuk dokter ----------------

  /// Pertanyaan untuk satu jadwal kontrol, urut waktu ditulis.
  List<DoctorQuestion> questionsOf(String controlId) => List.unmodifiable(_questions[controlId] ?? const []);

  /// Penulisnya sendiri atau pasien boleh menghapus pertanyaan.
  bool canDelete(DoctorQuestion question) {
    final owner = _ownerId;
    return _remote == null || owner == null || question.createdBy == owner || question.patientId == owner;
  }

  /// Mengambil pertanyaan terbaru dari server. Jika gagal, salinan HP dipakai.
  Future<void> loadQuestions(String controlId) async {
    final remote = _remote;
    if (remote == null) return;
    try {
      final fresh = await remote.fetchQuestions(controlId);
      _questions[controlId] = fresh;
      await _saveQuestions();
    } catch (error) {
      debugPrint('Pertanyaan untuk dokter tidak bisa diambil: $error');
    }
  }

  /// Menambah pertanyaan. Mengembalikan pesan galat, atau null jika berhasil.
  Future<String?> addQuestion(ControlVisit visit, String text) async {
    final clean = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return 'Tulis pertanyaannya dulu.';
    if (clean.length > DoctorQuestion.maxLength) {
      return 'Pertanyaan terlalu panjang (maksimal ${DoctorQuestion.maxLength} huruf).';
    }
    var question = DoctorQuestion(
      id: newId(),
      controlId: visit.id,
      patientId: visit.patientId,
      text: clean,
      createdAt: _clock(),
      createdBy: _ownerId,
    );
    final remote = _remote;
    if (remote != null) {
      try {
        question = await remote.addQuestion(question);
      } catch (error) {
        debugPrint('Pertanyaan untuk dokter belum tersimpan: $error');
        return offlineMessage;
      }
    }
    (_questions[visit.id] ??= []).add(question);
    await _saveQuestions();
    return null;
  }

  /// Menghapus pertanyaan. Mengembalikan pesan galat, atau null jika berhasil.
  Future<String?> removeQuestion(DoctorQuestion question) async {
    final remote = _remote;
    if (remote != null) {
      try {
        await remote.deleteQuestion(question);
      } catch (error) {
        debugPrint('Pertanyaan untuk dokter belum terhapus: $error');
        return offlineMessage;
      }
    }
    _questions[question.controlId]?.removeWhere((q) => q.id == question.id);
    await _saveQuestions();
    return null;
  }

  Future<void> _saveQuestions() async {
    await _prefs?.setString(
      questionsKey,
      jsonEncode([for (final list in _questions.values) for (final q in list) q.toJson()]),
    );
    notifyListeners();
  }

  // ---------------- Data dari layanan lain ----------------

  static DoctorReportData _dataFromServices(ControlVisit visit, List<DoctorQuestion> questions, DateTime now) {
    // Riwayat sudah urut terbaru di atas.
    final last = controls
        .historyOf(visit.patientId)
        .where((v) => v.id != visit.id && v.date.isBefore(visit.date) && v.date.isBefore(now))
        .firstOrNull;
    return DoctorReportData.build(
      period: ReportPeriod.since(last?.date, now),
      schedules: medicationSchedules.schedulesFor(visit.patientId),
      dosesOn: (day) => doseLogs.dosesOn(visit.patientId, day, now: now),
      records: healthRecords.recordsOf(visit.patientId),
      questions: questions,
    );
  }

  static Future<void> _refreshServices() async {
    await medicationSchedules.refresh();
    await Future.wait([doseLogs.refresh(), healthRecords.refresh(), controls.refresh()]);
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final doctorReports = DoctorReportService(remote: SupabaseDoctorReportRemote());
