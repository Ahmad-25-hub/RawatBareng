import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/medication_schedule.dart';

/// Tempat penyimpanan jadwal obat di server (D2).
///
/// `MedicationScheduleService` memakai ini untuk membaca dan menulis jadwal.
/// Unit test boleh memakai implementasi palsu.
abstract class MedicationScheduleRemote {
  /// Semua jadwal yang boleh dilihat pengguna yang sedang masuk: jadwalnya
  /// sendiri, atau jadwal pasien yang tertaut (diatur RLS di database).
  Future<List<MedicationSchedule>> fetchAll();

  Future<void> upsert(MedicationSchedule schedule);

  Future<void> delete(String scheduleId);

  /// Memanggil [onChange] setiap ada jadwal yang berubah di server.
  /// Mengembalikan fungsi untuk berhenti mendengarkan.
  Future<void> Function() watch(void Function() onChange);
}

/// Jadwal obat di tabel `medication_schedules` Supabase.
class SupabaseMedicationScheduleRemote implements MedicationScheduleRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseMedicationScheduleRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'medication_schedules';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<List<MedicationSchedule>> fetchAll() async {
    final rows = await _db.from(_table).select().timeout(_timeout);
    return [for (final row in rows) MedicationSchedule.fromRow(row)];
  }

  @override
  Future<void> upsert(MedicationSchedule schedule) =>
      _db.from(_table).upsert(schedule.toRow()).timeout(_timeout);

  @override
  Future<void> delete(String scheduleId) =>
      _db.from(_table).delete().eq('id', scheduleId).timeout(_timeout);

  @override
  Future<void> Function() watch(void Function() onChange) {
    final channel = _db
        .channel('jadwal-obat-${DateTime.now().microsecondsSinceEpoch}')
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
