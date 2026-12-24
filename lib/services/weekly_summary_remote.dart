import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/weekly_summary.dart';

/// Tempat penyimpanan ringkasan mingguan di server (AI-3).
///
/// `WeeklySummaryService` memakai ini. Unit test boleh memakai implementasi
/// palsu.
abstract class WeeklySummaryRemote {
  /// Ringkasan satu pasien untuk satu periode, atau null jika belum dibuat.
  Future<WeeklySummary?> fetch(String patientId, WeekPeriod period);

  /// Menyimpan ringkasan baru. Jika HP lain sudah lebih dulu menyimpan
  /// ringkasan periode yang sama, yang dikembalikan adalah ringkasan itu.
  Future<WeeklySummary> insert(WeeklySummary summary);
}

/// Ringkasan mingguan di tabel `weekly_summaries` Supabase.
class SupabaseWeeklySummaryRemote implements WeeklySummaryRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseWeeklySummaryRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'weekly_summaries';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<WeeklySummary?> fetch(String patientId, WeekPeriod period) async {
    final row = await _db
        .from(_table)
        .select()
        .eq('patient_id', patientId)
        .eq('week_start', period.startKey)
        .maybeSingle()
        .timeout(_timeout);
    return row == null ? null : WeeklySummary.fromRow(row);
  }

  @override
  Future<WeeklySummary> insert(WeeklySummary summary) async {
    try {
      final row = await _db.from(_table).insert(summary.toRow()).select().single().timeout(_timeout);
      return WeeklySummary.fromRow(row);
    } on PostgrestException catch (error) {
      // 23505: ringkasan periode ini sudah disimpan HP lain.
      if (error.code != '23505') rethrow;
      return await fetch(summary.patientId, summary.period) ?? summary;
    }
  }
}
