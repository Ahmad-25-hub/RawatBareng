import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/dose_log.dart';

/// Tempat penyimpanan catatan minum obat di server (D4).
///
/// `DoseLogService` memakai ini untuk membaca dan mengirim catatan.
/// Unit test boleh memakai implementasi palsu.
abstract class DoseLogRemote {
  /// Catatan yang dijawab sejak [since] dan boleh dilihat pengguna yang
  /// sedang masuk (miliknya sendiri, atau pasien yang tertaut; diatur RLS).
  Future<List<DoseLog>> fetchSince(DateTime since);

  /// Mengirim catatan baru atau menimpa jawaban untuk dosis yang sama.
  Future<void> upsert(List<DoseLog> logs);

  /// Memanggil [onChange] setiap ada catatan yang berubah di server.
  /// Mengembalikan fungsi untuk berhenti mendengarkan.
  Future<void> Function() watch(void Function() onChange);
}

/// Catatan minum obat di tabel `dose_logs` Supabase.
class SupabaseDoseLogRemote implements DoseLogRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseDoseLogRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'dose_logs';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<List<DoseLog>> fetchSince(DateTime since) async {
    final rows = await _db
        .from(_table)
        .select()
        .gte('answered_at', since.toUtc().toIso8601String())
        .timeout(_timeout);
    return [for (final row in rows) DoseLog.fromRow(row)];
  }

  @override
  Future<void> upsert(List<DoseLog> logs) => _db
      .from(_table)
      .upsert([for (final log in logs) log.toRow()], onConflict: 'patient_id,dose_key')
      .timeout(_timeout);

  @override
  Future<void> Function() watch(void Function() onChange) {
    final channel = _db
        .channel('catat-minum-${DateTime.now().microsecondsSinceEpoch}')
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
