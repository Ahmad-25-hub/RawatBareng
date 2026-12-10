import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/clinic_link.dart';
import 'account_service.dart';

/// Tempat penyimpanan tautan klinik di server.
///
/// `ClinicLinkService` memakai ini; unit test boleh memakai versi palsu.
abstract class ClinicLinkRemote {
  /// Semua klinik yang meminta atau sudah tertaut dengan pasien ini.
  Future<List<ClinicLink>> fetchMine(String patientId);

  /// Pasien menyetujui klinik (RPC `approve_clinic_link`).
  Future<void> approve(String clinicId);

  /// Menolak permintaan atau mencabut akses klinik.
  Future<void> remove(String clinicId, String patientId);

  /// Memanggil [onChange] setiap tautan pasien ini berubah, misalnya ada
  /// permintaan baru dari klinik. Mengembalikan fungsi untuk berhenti.
  Future<void> Function() watch(String patientId, void Function() onChange);
}

/// Tautan klinik di tabel `clinic_patients` Supabase. Batas aksesnya diatur
/// RLS: pasien hanya melihat dan menghapus tautannya sendiri.
class SupabaseClinicLinkRemote implements ClinicLinkRemote {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  SupabaseClinicLinkRemote([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _table = 'clinic_patients';
  static const _timeout = Duration(seconds: 10);

  @override
  Future<List<ClinicLink>> fetchMine(String patientId) async {
    final rows = await _db
        .from(_table)
        .select('clinic_id, status, created_at, approved_at, clinics(name, address)')
        .eq('patient_id', patientId)
        .order('created_at')
        .timeout(_timeout);
    return [for (final row in rows) ClinicLink.fromRow(row)];
  }

  @override
  Future<void> approve(String clinicId) =>
      _db.rpc('approve_clinic_link', params: {'p_clinic': clinicId}).timeout(_timeout);

  @override
  Future<void> remove(String clinicId, String patientId) => _db
      .from(_table)
      .delete()
      .match({'clinic_id': clinicId, 'patient_id': patientId})
      .timeout(_timeout);

  /// Tanpa filter kolom: Realtime tidak mengirim event DELETE yang difilter,
  /// padahal klinik bisa membatalkan permintaannya. RLS tetap membatasi baris
  /// yang dikirim.
  @override
  Future<void> Function() watch(String patientId, void Function() onChange) {
    final channel = _db
        .channel('klinik-saya-${DateTime.now().microsecondsSinceEpoch}')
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

/// Halaman "Klinik saya" milik pasien: permintaan dari klinik, klinik yang
/// sudah disetujui, dan mencabut aksesnya.
///
/// Pasangan fitur K6 di dashboard klinik. Data tidak disimpan di HP: tanpa
/// internet, permintaan klinik memang tidak bisa disetujui.
class ClinicLinkService extends ChangeNotifier {
  ClinicLinkService(this._remote);

  final ClinicLinkRemote _remote;

  static const _timeout = Duration(seconds: 10);

  String? _patientId;
  List<ClinicLink> _links = [];
  Future<void> Function()? _stopWatching;

  /// Sudah pernah berhasil dimuat untuk akun ini.
  bool loaded = false;

  /// Pesan jika pemuatan terakhir gagal.
  String? loadError;

  /// Permintaan klinik yang belum disetujui.
  List<ClinicLink> get waiting => [for (final link in _links) if (!link.isApproved) link];

  /// Klinik yang sudah disetujui dan bisa melihat data pasien.
  List<ClinicLink> get linked => [for (final link in _links) if (link.isApproved) link];

  /// Dipanggil `main.dart` setiap akun berganti. Isi null jika yang masuk
  /// bukan pasien (keluarga tidak punya halaman ini).
  Future<void> useAccount(String? patientId) async {
    if (patientId == _patientId) {
      if (patientId != null) unawaited(refresh());
      return;
    }
    await _stopWatching?.call();
    _stopWatching = null;
    _patientId = patientId;
    _links = [];
    loaded = false;
    loadError = null;
    notifyListeners();
    if (patientId == null) return;

    _stopWatching = _remote.watch(patientId, () => unawaited(refresh()));
    await refresh();
  }

  /// Mengambil ulang tautan dari server. Jika gagal, daftar terakhir tetap
  /// ditampilkan bersama pesan kesalahan.
  Future<void> refresh() async {
    final patientId = _patientId;
    if (patientId == null) return;
    try {
      final links = await _remote.fetchMine(patientId).timeout(_timeout);
      if (patientId != _patientId) return; // akun sudah berganti
      _links = links;
      loaded = true;
      loadError = null;
    } catch (error) {
      debugPrint('Tautan klinik tidak bisa diambil: $error');
      if (patientId != _patientId) return;
      loadError = AccountService.offlineMessage;
    }
    notifyListeners();
  }

  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> approve(ClinicLink link) => _call(() => _remote.approve(link.clinicId));

  /// Menolak permintaan atau mencabut akses. Mengembalikan pesan kesalahan,
  /// atau null jika berhasil.
  Future<String?> remove(ClinicLink link) {
    final patientId = _patientId;
    if (patientId == null) return Future.value(null);
    return _call(() => _remote.remove(link.clinicId, patientId));
  }

  /// Pesan dari database (RPC) sudah berbahasa Indonesia, sama dengan
  /// `AccountService`.
  Future<String?> _call(Future<void> Function() action) async {
    try {
      await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      return error.message;
    } catch (error) {
      debugPrint('Perintah tautan klinik gagal: $error');
      return AccountService.offlineMessage;
    }
    await refresh();
    return null;
  }

  @override
  void dispose() {
    unawaited(_stopWatching?.call());
    super.dispose();
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final clinicLinks = ClinicLinkService(SupabaseClinicLinkRemote());
