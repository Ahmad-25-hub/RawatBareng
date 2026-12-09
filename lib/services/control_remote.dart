import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/control_visit.dart';

/// Tempat penyimpanan jadwal kontrol di server (D6).
///
/// `ControlService` memakai ini untuk membaca dan menulis jadwal.
/// Unit test boleh memakai implementasi palsu.
abstract class ControlRemote {
  /// Semua jadwal kontrol yang boleh dilihat pengguna yang sedang masuk,
  /// termasuk yang dibuat klinik (diatur RLS).
  Future<List<ControlVisit>> fetchAll();

  Future<void> insert(ControlVisit visit);

  /// Mengubah jadwal yang sudah ada. Pemilik jadwal (pasien atau klinik)
  /// tidak berubah.
  Future<void> update(ControlVisit visit);

  Future<void> delete(String visitId);

  /// Memanggil [onChange] setiap ada jadwal yang berubah di server.
  /// Mengembalikan fungsi untuk berhenti mendengarkan.
  Future<void> Function() watch(void Function() onChange);
}

/// Jadwal kontrol di tabel `control_visits` Supabase.
class SupabaseControlRemote implements ControlRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseControlRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'control_visits';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<List<ControlVisit>> fetchAll() async {
    final rows = await _db.from(_table).select('*, clinics(name)').timeout(_timeout);
    return [for (final row in rows) ControlVisit.fromRow(row)];
  }

  @override
  Future<void> insert(ControlVisit visit) =>
      _db.from(_table).insert(visit.toRow()).timeout(_timeout);

  @override
  Future<void> update(ControlVisit visit) => _db
      .from(_table)
      .update(visit.toRow()
        ..remove('id')
        ..remove('patient_id'))
      .eq('id', visit.id)
      .timeout(_timeout);

  @override
  Future<void> delete(String visitId) =>
      _db.from(_table).delete().eq('id', visitId).timeout(_timeout);

  @override
  Future<void> Function() watch(void Function() onChange) {
    final channel = _db
        .channel('jadwal-kontrol-${DateTime.now().microsecondsSinceEpoch}')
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
