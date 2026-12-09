import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/health_record.dart';

/// Server menolak data (misalnya melanggar aturan di database). Berbeda dengan
/// gangguan internet: mengirim ulang tidak akan berhasil.
class ServerRejected implements Exception {
  ServerRejected(this.message);

  final String message;

  @override
  String toString() => 'ServerRejected: $message';
}

/// Tempat penyimpanan catatan kesehatan di server (D7).
///
/// `HealthRecordService` memakai ini untuk membaca dan mengirim catatan.
/// Unit test boleh memakai implementasi palsu.
abstract class HealthRecordRemote {
  /// Catatan sejak [since] yang boleh dilihat pengguna yang sedang masuk
  /// (miliknya sendiri, atau pasien yang tertaut; diatur RLS).
  Future<List<HealthRecord>> fetchSince(DateTime since);

  /// Melempar [ServerRejected] jika server menolak catatan ini.
  Future<void> upsert(HealthRecord record);

  Future<void> delete(String recordId);

  /// Memanggil [onChange] setiap ada catatan yang berubah di server.
  /// Mengembalikan fungsi untuk berhenti mendengarkan.
  Future<void> Function() watch(void Function() onChange);
}

/// Catatan kesehatan di tabel `health_records` Supabase.
class SupabaseHealthRecordRemote implements HealthRecordRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseHealthRecordRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'health_records';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<List<HealthRecord>> fetchSince(DateTime since) async {
    final rows = await _db
        .from(_table)
        .select()
        .gte('recorded_at', since.toUtc().toIso8601String())
        .timeout(_timeout);
    return [for (final row in rows) HealthRecord.fromRow(row)];
  }

  @override
  Future<void> upsert(HealthRecord record) => _rejectable(
        () => _db.from(_table).upsert(record.toRow()).timeout(_timeout),
      );

  @override
  Future<void> delete(String recordId) => _rejectable(
        () => _db.from(_table).delete().eq('id', recordId).timeout(_timeout),
      );

  /// Penolakan karena isi data (aturan tabel atau RLS) diubah jadi
  /// [ServerRejected]. Gangguan lain (internet, sesi kedaluwarsa) dibiarkan
  /// supaya dicoba lagi nanti.
  Future<void> _rejectable(Future<Object?> Function() action) async {
    try {
      await action();
    } on PostgrestException catch (error) {
      final code = error.code ?? '';
      // 22xxx: isi data salah, 23xxx: melanggar aturan tabel, 42501: RLS.
      if (code.startsWith('22') || code.startsWith('23') || code == '42501') {
        throw ServerRejected(error.message);
      }
      rethrow;
    }
  }

  @override
  Future<void> Function() watch(void Function() onChange) {
    final channel = _db
        .channel('catatan-kesehatan-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: _table,
          callback: (_) => onChange(),
        )
        .subscribe();
    return () => _db.removeChannel(channel);
  }
}
