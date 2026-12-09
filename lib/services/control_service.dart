import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/control_visit.dart';
import '../utils.dart';
import 'control_remote.dart';

/// Menyimpan jadwal kontrol (fitur D6).
///
/// Jika [remote] diisi (di aplikasi: Supabase), jadwal disimpan di server
/// dulu, baru di HP, sama seperti jadwal obat (D2). Jadwal yang dibuat klinik
/// lewat dashboard web ikut tampil. Tanpa [remote] (unit test), jadwal hanya
/// disimpan di HP dan diisi data demo.
///
/// Setiap perubahan mengembalikan pesan kesalahan, atau null jika berhasil.
class ControlService extends ChangeNotifier {
  ControlService({this._remote});

  static const storageKey = 'controls';

  /// Akun pemilik salinan jadwal di HP.
  static const ownerKey = 'controls_owner_v1';

  static const offlineMessage = 'Belum tersimpan. Periksa koneksi internet lalu coba lagi.';

  final ControlRemote? _remote;

  late SharedPreferences _prefs;
  List<ControlVisit> _visits = [];

  /// Akun yang sedang masuk (hanya dipakai jika tersambung ke server).
  String? _ownerId;
  Future<void> Function()? _stopWatching;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null && _remote == null) {
      _addDemoData();
      await _save();
    } else if (saved != null) {
      try {
        _visits = [for (final json in jsonDecode(saved)) ControlVisit.fromJson(json)];
      } catch (error) {
        // Data rusak tidak boleh membuat aplikasi gagal dibuka.
        debugPrint('Jadwal kontrol tidak terbaca: $error');
      }
    }
  }

  /// Jadwal yang akan datang, yang paling dekat di urutan pertama.
  List<ControlVisit> upcomingOf(String patientId) => _visits
      .where((v) => v.patientId == patientId && v.isUpcoming)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));

  /// Riwayat: sudah selesai atau tanggalnya sudah lewat. Terbaru di atas.
  List<ControlVisit> historyOf(String patientId) => _visits
      .where((v) => v.patientId == patientId && !v.isUpcoming)
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));

  ControlVisit? nextOf(String patientId) => upcomingOf(patientId).firstOrNull;

  // ---------------- Mengubah jadwal ----------------

  /// Menambah jadwal baru, atau mengganti jadwal dengan id yang sama.
  Future<String?> save(ControlVisit visit) {
    final exists = _visits.any((v) => v.id == visit.id);
    return _change(
      (remote) => exists ? remote.update(visit) : remote.insert(visit),
      () {
        _visits.removeWhere((v) => v.id == visit.id);
        _visits.add(visit);
      },
    );
  }

  Future<String?> delete(ControlVisit visit) => _change(
        (remote) => remote.delete(visit.id),
        () => _visits.removeWhere((v) => v.id == visit.id),
      );

  Future<String?> setReferralReady(ControlVisit visit, bool ready) =>
      save(visit.copyWith(referralReady: ready));

  Future<String?> markDone(ControlVisit visit) => save(visit.copyWith(done: true));

  /// Menjalankan perubahan di server dulu (jika tersambung), lalu di HP.
  Future<String?> _change(
    Future<void> Function(ControlRemote remote) onServer,
    void Function() onPhone,
  ) async {
    final remote = _remote;
    if (remote != null) {
      try {
        await onServer(remote);
      } catch (error) {
        debugPrint('Jadwal kontrol gagal disimpan ke server: $error');
        return offlineMessage;
      }
    }
    onPhone();
    await _saveAndNotify();
    return null;
  }

  // ---------------- Sinkron dengan server ----------------

  /// Dipanggil saat aplikasi dibuka dan setiap kali akun berubah (lihat
  /// `main.dart`). Pola yang sama dengan jadwal obat (D2).
  Future<void> useAccount(String? userId) async {
    final remote = _remote;
    if (remote == null) return;
    if (userId == _ownerId) {
      if (userId != null) unawaited(refresh());
      return;
    }

    await _stopWatching?.call();
    _stopWatching = null;
    _ownerId = userId;
    if (_prefs.getString(ownerKey) != userId) {
      // Jadwal akun sebelumnya tidak boleh terbawa ke akun ini.
      _visits = [];
      await _saveAndNotify();
    }
    if (userId == null) return;

    _stopWatching = remote.watch(() => unawaited(refresh()));
    unawaited(refresh());
  }

  /// Mengambil ulang semua jadwal dari server. Jika gagal (misalnya tidak ada
  /// internet), salinan di HP tetap dipakai.
  Future<void> refresh() async {
    final remote = _remote;
    final owner = _ownerId;
    if (remote == null || owner == null) return;
    try {
      final fresh = await remote.fetchAll();
      if (owner != _ownerId) return; // akun sudah berganti
      if (_encode(fresh) == _encode(_visits)) return;
      _visits = fresh;
      await _saveAndNotify();
    } catch (error) {
      debugPrint('Jadwal kontrol tidak bisa diambil dari server: $error');
    }
  }

  /// Urutan tetap (menurut id) supaya dua isi yang sama bisa dibandingkan.
  static String _encode(List<ControlVisit> visits) {
    final sorted = List.of(visits)..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([for (final v in sorted) v.toJson()]);
  }

  Future<void> _save() async {
    await _prefs.setString(storageKey, jsonEncode([for (final v in _visits) v.toJson()]));
    final owner = _ownerId;
    if (owner == null) {
      await _prefs.remove(ownerKey);
    } else {
      await _prefs.setString(ownerKey, owner);
    }
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  // ---------------- Data demo ----------------

  void _addDemoData() {
    final today = dateOnly(DateTime.now());
    _visits = [
      ControlVisit(
        id: 'k1',
        patientId: DemoIds.siti,
        date: today.add(const Duration(days: 6)),
        place: 'RSUD Kota',
        doctor: 'Poli Penyakit Dalam · dr. Hendra',
        note: 'Bawa buku kontrol dan hasil lab terakhir',
      ),
      ControlVisit(
        id: 'k2',
        patientId: DemoIds.siti,
        date: today.subtract(const Duration(days: 24)),
        place: 'RSUD Kota',
        doctor: 'Poli Penyakit Dalam · dr. Hendra',
        referralReady: true,
        done: true,
      ),
      ControlVisit(
        id: 'k3',
        patientId: DemoIds.budi,
        date: today.add(const Duration(days: 20)),
        place: 'Puskesmas Sukamaju',
        doctor: 'Poli Umum',
      ),
    ];
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final controls = ControlService(remote: SupabaseControlRemote());
