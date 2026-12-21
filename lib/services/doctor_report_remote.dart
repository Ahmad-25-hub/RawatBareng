import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/doctor_report.dart';

/// Tempat penyimpanan laporan untuk dokter dan pertanyaannya di server (AI-4).
///
/// `DoctorReportService` memakai ini. Unit test boleh memakai implementasi
/// palsu.
abstract class DoctorReportRemote {
  /// Laporan untuk satu jadwal kontrol, atau null jika belum dibuat.
  Future<DoctorReport?> fetchReport(String controlId);

  /// Menyimpan laporan baru. Jika HP lain sudah lebih dulu menyimpan laporan
  /// untuk kontrol yang sama, yang dikembalikan adalah laporan itu.
  Future<DoctorReport> insertReport(DoctorReport report);

  /// Mengganti laporan yang sudah ada dengan versi yang lebih baru.
  Future<DoctorReport> replaceReport(DoctorReport report);

  /// Pertanyaan untuk dokter pada satu jadwal kontrol, urut waktu ditulis.
  Future<List<DoctorQuestion>> fetchQuestions(String controlId);

  Future<DoctorQuestion> addQuestion(DoctorQuestion question);

  Future<void> deleteQuestion(DoctorQuestion question);
}

/// Tabel `doctor_reports` dan `doctor_questions` di Supabase.
class SupabaseDoctorReportRemote implements DoctorReportRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseDoctorReportRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _reports = 'doctor_reports';
  static const _questions = 'doctor_questions';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<DoctorReport?> fetchReport(String controlId) async {
    final row = await _db.from(_reports).select().eq('control_id', controlId).maybeSingle().timeout(_timeout);
    return row == null ? null : DoctorReport.fromRow(row);
  }

  @override
  Future<DoctorReport> insertReport(DoctorReport report) async {
    try {
      final row = await _db.from(_reports).insert(report.toRow()).select().single().timeout(_timeout);
      return DoctorReport.fromRow(row);
    } on PostgrestException catch (error) {
      // 23505: laporan kontrol ini sudah disimpan HP lain.
      if (error.code != '23505') rethrow;
      return await fetchReport(report.controlId) ?? report;
    }
  }

  @override
  Future<DoctorReport> replaceReport(DoctorReport report) async {
    final row = await _db
        .from(_reports)
        .update(report.toRow())
        .eq('control_id', report.controlId)
        .select()
        .maybeSingle()
        .timeout(_timeout);
    // Laporan lama sudah terhapus: simpan sebagai laporan baru.
    return row == null ? insertReport(report) : DoctorReport.fromRow(row);
  }

  @override
  Future<List<DoctorQuestion>> fetchQuestions(String controlId) async {
    final rows = await _db
        .from(_questions)
        .select()
        .eq('control_id', controlId)
        .order('created_at')
        .timeout(_timeout);
    return [for (final row in rows) DoctorQuestion.fromRow(row)];
  }

  @override
  Future<DoctorQuestion> addQuestion(DoctorQuestion question) async {
    final row = await _db.from(_questions).insert(question.toRow()).select().single().timeout(_timeout);
    return DoctorQuestion.fromRow(row);
  }

  @override
  Future<void> deleteQuestion(DoctorQuestion question) async {
    await _db.from(_questions).delete().eq('id', question.id).timeout(_timeout);
  }
}
