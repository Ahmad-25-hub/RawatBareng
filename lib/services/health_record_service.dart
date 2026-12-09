import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/health_record.dart';
import 'health_record_remote.dart';

/// Menyimpan catatan tensi, gula darah, dan keluhan (fitur D7).
///
/// Jika [remote] diisi (di aplikasi: Supabase), catatan langsung disimpan di
/// HP lalu dikirim ke server di latar belakang, sama seperti catat minum (D4).
/// Catatan baru, ubahan, dan penghapusan yang belum terkirim (misalnya saat
/// offline) disimpan di antrean dan dikirim ulang nanti.
/// Tanpa [remote] (unit test), catatan hanya disimpan di HP dan diisi demo.
class HealthRecordService extends ChangeNotifier {
  HealthRecordService({this._remote});

  static const storageKey = 'records';

  /// Perubahan yang belum terkirim: id catatan → catatan (null = dihapus).
  static const pendingKey = 'records_pending_v1';

  /// Akun pemilik salinan catatan di HP.
  static const ownerKey = 'records_owner_v1';

  /// Riwayat yang diambil dari server.
  static const historyDays = 365;

  final HealthRecordRemote? _remote;

  late SharedPreferences _prefs;
  List<HealthRecord> _records = [];
  final _pending = <String, HealthRecord?>{};

  /// Akun yang sedang masuk (hanya dipakai jika tersambung ke server).
  String? _ownerId;
  Future<void> Function()? _stopWatching;
  bool _sending = false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null && _remote == null) {
      _addDemoData();
      await _save();
      return;
    }
    try {
      if (saved != null) {
        _records = [for (final json in jsonDecode(saved)) HealthRecord.fromJson(json)];
      }
      for (final item in jsonDecode(_prefs.getString(pendingKey) ?? '[]')) {
        final record = item['record'];
        _pending[item['id'] as String] = record == null ? null : HealthRecord.fromJson(record);
      }
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Catatan kesehatan tidak terbaca: $error');
    }
  }

  /// Jumlah perubahan yang belum terkirim ke server.
  int get pendingCount => _pending.length;

  /// Catatan milik satu pasien, yang terbaru di urutan pertama.
  /// Isi [type] untuk mengambil satu jenis saja.
  List<HealthRecord> recordsOf(String patientId, {RecordType? type}) => _records
      .where((r) => r.patientId == patientId && (type == null || r.type == type))
      .toList()
    ..sort((a, b) => b.time.compareTo(a.time));

  HealthRecord? latestOf(String patientId, RecordType type) =>
      recordsOf(patientId, type: type).firstOrNull;

  /// Menambah catatan baru, atau mengganti catatan dengan id yang sama.
  Future<void> save(HealthRecord record) async {
    _records.removeWhere((r) => r.id == record.id);
    _records.add(record);
    await _queue(record.id, record, record.patientId);
  }

  Future<void> delete(HealthRecord record) async {
    _records.removeWhere((r) => r.id == record.id);
    await _queue(record.id, null, record.patientId);
  }

  // ---------------- Sinkron dengan server ----------------

  /// Dipanggil saat aplikasi dibuka, saat kembali dibuka, dan setiap kali
  /// akun berubah (lihat `main.dart`).
  Future<void> useAccount(String? userId) async {
    final remote = _remote;
    if (remote == null) return;
    if (userId == _ownerId) {
      if (userId != null) unawaited(refresh());
      return;
    }

    // Kirim dulu perubahan akun sebelumnya selagi masih bisa.
    await _send();
    await _stopWatching?.call();
    _stopWatching = null;
    _ownerId = userId;
    if (_prefs.getString(ownerKey) != userId) {
      // Catatan akun sebelumnya tidak boleh terbawa ke akun ini.
      _records = [];
      _pending.clear();
      await _saveAndNotify();
    }
    if (userId == null) return;

    _stopWatching = remote.watch(() => unawaited(refresh()));
    unawaited(refresh());
  }

  /// Mengirim antrean, lalu mengambil ulang catatan dari server. Jika gagal
  /// (misalnya tidak ada internet), salinan di HP tetap dipakai.
  Future<void> refresh() async {
    final remote = _remote;
    final owner = _ownerId;
    if (remote == null || owner == null) return;
    await _send();
    try {
      final since = DateTime.now().subtract(const Duration(days: historyDays));
      final fresh = await remote.fetchSince(since);
      if (owner != _ownerId) return; // akun sudah berganti
      // Perubahan yang belum terkirim lebih baru daripada isi server.
      final merged = {for (final record in fresh) record.id: record};
      _pending.forEach((id, record) {
        if (record == null) {
          merged.remove(id);
        } else {
          merged[id] = record;
        }
      });
      if (_encode(merged.values) == _encode(_records)) return;
      _records = merged.values.toList();
      await _saveAndNotify();
    } catch (error) {
      debugPrint('Catatan kesehatan tidak bisa diambil dari server: $error');
    }
  }

  /// Menyimpan di HP dulu supaya layar langsung berubah, lalu mengirim ke
  /// server tanpa ditunggu. Hanya catatan milik akun sendiri yang dikirim.
  Future<void> _queue(String id, HealthRecord? record, String patientId) async {
    final sync = _remote != null && patientId == _ownerId;
    if (sync) _pending[id] = record;
    await _saveAndNotify();
    if (sync) unawaited(_send());
  }

  /// Mengirim antrean satu per satu. Jika internet putus, sisanya tetap di
  /// antrean. Jika server menolak satu catatan, catatan itu dibuang dari
  /// antrean (mengirim ulang tidak akan berhasil) dan hilang saat refresh.
  Future<void> _send() async {
    final remote = _remote;
    if (remote == null || _ownerId == null || _pending.isEmpty || _sending) return;
    _sending = true;
    try {
      for (final MapEntry(key: id, value: record) in Map.of(_pending).entries) {
        try {
          if (record == null) {
            await remote.delete(id);
          } else {
            await remote.upsert(record);
          }
        } on ServerRejected catch (error) {
          debugPrint('Catatan $id ditolak server: $error');
        }
        // Perubahan yang dibuat lagi selama pengiriman tetap di antrean.
        if (identical(_pending[id], record)) _pending.remove(id);
      }
    } catch (error) {
      debugPrint('Catatan kesehatan belum terkirim, dicoba lagi nanti: $error');
    } finally {
      _sending = false;
      await _save();
    }
  }

  /// Urutan tetap (menurut id) supaya dua isi yang sama bisa dibandingkan.
  static String _encode(Iterable<HealthRecord> records) {
    final sorted = records.toList()..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([for (final r in sorted) r.toJson()]);
  }

  Future<void> _save() async {
    await _prefs.setString(storageKey, jsonEncode([for (final r in _records) r.toJson()]));
    await _prefs.setString(
      pendingKey,
      jsonEncode([
        for (final MapEntry(key: id, value: record) in _pending.entries)
          {'id': id, 'record': record?.toJson()},
      ]),
    );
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
    final now = DateTime.now();

    /// Jam tertentu, [daysAgo] hari yang lalu.
    DateTime at(int daysAgo, int hour, [int minute = 0]) =>
        DateTime(now.year, now.month, now.day - daysAgo, hour, minute);

    // Tensi pagi Ibu Siti selama 7 hari
    const sitiTensi = [(138, 88), (142, 90), (135, 85), (150, 95), (146, 92), (136, 86), (140, 90)];

    _records = [
      for (var i = 0; i < sitiTensi.length; i++)
        HealthRecord(
          id: 'r-siti-t$i',
          patientId: DemoIds.siti,
          type: RecordType.tensi,
          time: at(6 - i, 7, 15),
          systolic: sitiTensi[i].$1,
          diastolic: sitiTensi[i].$2,
        ),
      HealthRecord(id: 'r-siti-g1', patientId: DemoIds.siti, type: RecordType.gulaDarah,
          time: at(5, 6, 30), sugar: 115, note: 'Gula darah puasa'),
      HealthRecord(id: 'r-siti-g2', patientId: DemoIds.siti, type: RecordType.gulaDarah,
          time: at(0, 6, 30), sugar: 120, note: 'Gula darah puasa'),
      HealthRecord(id: 'r-siti-k1', patientId: DemoIds.siti, type: RecordType.keluhan,
          time: at(3, 8), note: 'Agak pusing setelah bangun tidur'),
      HealthRecord(id: 'r-siti-k2', patientId: DemoIds.siti, type: RecordType.keluhan,
          time: at(1, 17, 30), note: 'Kaki sedikit bengkak di sore hari'),
      HealthRecord(id: 'r-budi-t1', patientId: DemoIds.budi, type: RecordType.tensi,
          time: at(2, 7), systolic: 128, diastolic: 82),
      HealthRecord(id: 'r-budi-t2', patientId: DemoIds.budi, type: RecordType.tensi,
          time: at(0, 7), systolic: 125, diastolic: 80),
      HealthRecord(id: 'r-budi-g1', patientId: DemoIds.budi, type: RecordType.gulaDarah,
          time: at(1, 12, 30), sugar: 182, note: 'Dua jam setelah makan siang'),
    ];
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final healthRecords = HealthRecordService(remote: SupabaseHealthRecordRemote());
