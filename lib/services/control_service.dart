import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/control_visit.dart';
import '../utils.dart';

/// Menyimpan jadwal kontrol (fitur D6).
///
/// Sementara disimpan di HP memakai shared_preferences.
/// Nanti diganti Supabase, sedangkan layar-layarnya tetap sama.
class ControlService extends ChangeNotifier {
  late SharedPreferences _prefs;
  List<ControlVisit> _visits = [];

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString('controls');
    if (saved == null) {
      _addDemoData();
      await _save();
    } else {
      _visits = [for (final json in jsonDecode(saved)) ControlVisit.fromJson(json)];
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

  /// Menambah jadwal baru, atau mengganti jadwal dengan id yang sama.
  Future<void> save(ControlVisit visit) async {
    _visits.removeWhere((v) => v.id == visit.id);
    _visits.add(visit);
    await _saveAndNotify();
  }

  Future<void> delete(ControlVisit visit) async {
    _visits.removeWhere((v) => v.id == visit.id);
    await _saveAndNotify();
  }

  Future<void> setReferralReady(ControlVisit visit, bool ready) async {
    visit.referralReady = ready;
    await _saveAndNotify();
  }

  Future<void> markDone(ControlVisit visit) async {
    visit.done = true;
    await _saveAndNotify();
  }

  Future<void> _save() async {
    await _prefs.setString('controls', jsonEncode([for (final v in _visits) v.toJson()]));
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
final controls = ControlService();
