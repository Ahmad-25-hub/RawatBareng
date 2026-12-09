import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/health_record.dart';

/// Menyimpan catatan tensi, gula darah, dan keluhan (fitur D7).
///
/// Sementara disimpan di HP memakai shared_preferences.
/// Nanti diganti Supabase, sedangkan layar-layarnya tetap sama.
class HealthRecordService extends ChangeNotifier {
  late SharedPreferences _prefs;
  List<HealthRecord> _records = [];

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString('records');
    if (saved == null) {
      _addDemoData();
      await _save();
    } else {
      _records = [for (final json in jsonDecode(saved)) HealthRecord.fromJson(json)];
    }
  }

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
    await _saveAndNotify();
  }

  Future<void> delete(HealthRecord record) async {
    _records.removeWhere((r) => r.id == record.id);
    await _saveAndNotify();
  }

  Future<void> _save() async {
    await _prefs.setString('records', jsonEncode([for (final r in _records) r.toJson()]));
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
final healthRecords = HealthRecordService();
