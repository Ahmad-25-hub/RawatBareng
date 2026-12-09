import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/medication_schedule.dart';
import '../utils.dart';
import 'medication_schedule_remote.dart';
import 'medication_schedule_source.dart';

/// Data obat sederhana untuk mencari ID obat yang sudah ada, misalnya dari
/// data stok (D5).
typedef KnownMedicine = ({String id, String name, String strength});

/// Menyimpan jadwal obat pasien (fitur D2).
///
/// Service ini adalah pemilik data jadwal. Pengingat (D3) dan stok (D5)
/// membacanya lewat [MedicationScheduleSource]. Setiap kali jadwal berubah,
/// service memanggil `notifyListeners()`; `main.dart` meneruskannya ke D3/D5
/// supaya pengingat disusun ulang dan perkiraan stok dihitung ulang.
///
/// Jika [remote] diisi (di aplikasi: Supabase), jadwal disimpan di server dan
/// salinannya di HP, supaya pengingat tetap terpasang saat offline. Jika
/// kosong (unit test), jadwal hanya disimpan di HP dan diisi data demo.
class MedicationScheduleService extends ChangeNotifier
    implements MedicationScheduleSource {
  MedicationScheduleService({DateTime Function()? clock, this._remote})
    : _clock = clock ?? DateTime.now;

  static const storageKey = 'medication_schedules_v1';

  /// Akun pemilik salinan jadwal di HP.
  static const ownerKey = 'medication_schedules_owner_v1';

  /// Key adapter sementara milik D3/D5 sebelum D2 selesai. Isinya dipindahkan
  /// satu kali supaya jadwal yang sudah ada di HP tidak hilang.
  static const legacyAdapterKey = 'medication_schedule_adapter_v1';

  final DateTime Function() _clock;
  final MedicationScheduleRemote? _remote;

  late SharedPreferences _prefs;
  List<MedicationSchedule> _schedules = [];
  bool _initialized = false;

  /// Akun yang sedang masuk (hanya dipakai jika tersambung ke server).
  String? _ownerId;
  Future<void> Function()? _stopWatching;

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();

    final saved = _prefs.getString(storageKey);
    if (saved != null) {
      _schedules = _decode(saved) ?? [];
    } else if (_remote == null) {
      final legacy = _prefs.getString(legacyAdapterKey);
      _schedules = (legacy == null ? null : _decode(legacy)) ?? _demoSchedules();
      await _save();
      if (legacy != null) await _prefs.remove(legacyAdapterKey);
    }
    _initialized = true;
  }

  // ---------------- Sinkron dengan server ----------------

  /// Dipanggil saat aplikasi dibuka dan setiap kali akun berubah (lihat
  /// `main.dart`).
  ///
  /// Salinan di HP langsung dipakai, lalu diperbarui dari server di latar
  /// belakang. Jika akunnya sama, jadwal hanya diambil ulang (misalnya setelah
  /// keluarga baru disetujui pasien).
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
      _schedules = [];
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
      if (_encode(fresh) == _encode(_schedules)) return;
      _schedules = fresh;
      await _saveAndNotify();
    } catch (error) {
      debugPrint('Jadwal obat tidak bisa diambil dari server: $error');
    }
  }

  // ---------------- Membaca jadwal ----------------

  /// Jadwal yang pengingatnya dipasang di HP ini (D3).
  ///
  /// Jika tersambung ke server, hanya jadwal milik akun yang sedang masuk.
  /// Jadwal pasien yang dilihat keluarga tidak ikut berbunyi di HP keluarga.
  @override
  List<MedicationSchedule> get allSchedules => List.unmodifiable(
    _remote == null
        ? _schedules
        : _schedules.where((schedule) => schedule.patientId == _ownerId),
  );

  /// Semua jadwal milik satu pasien, urut nama obat lalu jam pertama.
  @override
  List<MedicationSchedule> schedulesFor(String patientId) =>
      _schedules.where((schedule) => schedule.patientId == patientId).toList()
        ..sort(_byNameThenTime);

  MedicationSchedule? scheduleById(String id) =>
      _schedules.where((schedule) => schedule.id == id).firstOrNull;

  /// Jadwal yang sedang berjalan pada [date] (bawaan: hari ini).
  List<MedicationSchedule> activeOf(String patientId, {DateTime? date}) {
    final day = date ?? _clock();
    return schedulesFor(
      patientId,
    ).where((schedule) => schedule.isActiveOn(day)).toList();
  }

  /// Jadwal yang tanggal mulainya belum tiba, yang paling dekat di atas.
  List<MedicationSchedule> upcomingOf(String patientId, {DateTime? date}) {
    final day = date ?? _clock();
    return schedulesFor(patientId)
        .where((schedule) => schedule.notStartedOn(day))
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  /// Jadwal yang tanggal selesainya sudah lewat, yang terbaru di atas.
  List<MedicationSchedule> finishedOf(String patientId, {DateTime? date}) {
    final day = date ?? _clock();
    return schedulesFor(patientId)
        .where((schedule) => schedule.endedBefore(day))
        .toList()
      ..sort((a, b) => b.endDate.compareTo(a.endDate));
  }

  /// Semua jam minum obat pasien pada [date], urut dari pagi ke malam.
  ///
  /// Inilah isi "Jadwal hari ini" di dashboard. Fitur catat minum (D4) cukup
  /// menambahkan status untuk setiap [ScheduledDose.doseKey].
  List<ScheduledDose> dosesOn(String patientId, DateTime date) {
    final day = dateOnly(date);
    final endOfDay = DateTime(day.year, day.month, day.day, 23, 59, 59);
    final doses = [
      for (final schedule in schedulesFor(patientId))
        for (final time in schedule.occurrencesBetween(day, endOfDay))
          ScheduledDose(schedule: schedule, time: time),
    ];
    doses.sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      if (byTime != 0) return byTime;
      return a.schedule.medicineName.toLowerCase().compareTo(
        b.schedule.medicineName.toLowerCase(),
      );
    });
    return doses;
  }

  // ---------------- Mengubah jadwal ----------------

  /// Memeriksa isian jadwal. Mengembalikan pesan kesalahan, atau null jika
  /// jadwal sudah benar.
  static String? validate(MedicationSchedule schedule) {
    if (schedule.medicineName.trim().isEmpty) return 'Nama obat wajib diisi';
    if (schedule.doseAmount < 1) {
      return 'Jumlah obat sekali minum minimal 1';
    }
    if (schedule.doseUnit.trim().isEmpty) return 'Pilih satuan obat';
    if (schedule.times.isEmpty) return 'Tambahkan minimal satu jam minum';
    if (schedule.uniqueTimes.length != schedule.times.length) {
      return 'Ada jam minum yang sama. Hapus salah satunya.';
    }
    if (dateOnly(schedule.endDate).isBefore(dateOnly(schedule.startDate))) {
      return 'Tanggal selesai tidak boleh sebelum tanggal mulai';
    }
    return null;
  }

  /// Menambah jadwal baru, atau mengganti jadwal dengan id yang sama.
  ///
  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> save(MedicationSchedule schedule) async {
    final error = validate(schedule);
    if (error != null) return error;

    final cleaned = schedule.copyWith(
      medicineName: schedule.medicineName.trim(),
      strength: schedule.strength.trim(),
      doseUnit: schedule.doseUnit.trim(),
      times: schedule.uniqueTimes,
      startDate: dateOnly(schedule.startDate),
      endDate: dateOnly(schedule.endDate),
      instruction: schedule.instruction.trim(),
      note: schedule.note.trim(),
    );

    final remote = _remote;
    if (remote != null) {
      try {
        await remote.upsert(cleaned);
      } catch (error) {
        debugPrint('Jadwal obat gagal disimpan ke server: $error');
        return 'Jadwal belum tersimpan. Periksa koneksi internet lalu coba lagi.';
      }
    }

    _schedules.removeWhere((item) => item.id == cleaned.id);
    _schedules.add(cleaned);
    await _saveAndNotify();
    return null;
  }

  /// Menghapus jadwal. Data stok obatnya tidak ikut dihapus.
  ///
  /// Mengembalikan false jika jadwal tidak ada atau gagal dihapus di server.
  Future<bool> delete(String scheduleId) async {
    if (scheduleById(scheduleId) == null) return false;

    final remote = _remote;
    if (remote != null) {
      try {
        await remote.delete(scheduleId);
      } catch (error) {
        debugPrint('Jadwal obat gagal dihapus di server: $error');
        return false;
      }
    }

    _schedules.removeWhere((schedule) => schedule.id == scheduleId);
    await _saveAndNotify();
    return true;
  }

  /// Menentukan ID obat yang stabil untuk menghubungkan jadwal dengan stok.
  ///
  /// 1. Jika obat dengan nama dan kekuatan yang sama sudah ada (di jadwal lain
  ///    atau di [knownMedicines], misalnya data stok), ID-nya dipakai lagi.
  ///    Jadi stok lama otomatis tersambung kembali.
  /// 2. Jika tidak ada, [currentId] dipakai. Ini untuk jadwal yang sedang
  ///    diubah, supaya tetap tersambung ke stok yang sama.
  /// 3. Jika keduanya tidak ada, dibuat ID baru, misalnya `med-amlodipin-5-mg`.
  String resolveMedicineId({
    required String patientId,
    required String medicineName,
    required String strength,
    String? currentId,
    Iterable<KnownMedicine> knownMedicines = const [],
  }) {
    final known = <KnownMedicine>[
      for (final schedule in schedulesFor(patientId))
        (
          id: schedule.medicineId,
          name: schedule.medicineName,
          strength: schedule.strength,
        ),
      ...knownMedicines,
    ];

    final wanted = _medicineKey(medicineName, strength);
    for (final medicine in known) {
      if (_medicineKey(medicine.name, medicine.strength) == wanted) {
        return medicine.id;
      }
    }
    if (currentId != null && currentId.isNotEmpty) return currentId;

    final usedIds = {for (final medicine in known) medicine.id};
    final base = [
      'med',
      _slug(medicineName),
      _slug(strength),
    ].where((part) => part.isNotEmpty).join('-');
    var id = base;
    for (var n = 2; usedIds.contains(id); n++) {
      id = '$base-$n';
    }
    return id;
  }

  // ---------------- Bantuan internal ----------------

  static int _byNameThenTime(MedicationSchedule a, MedicationSchedule b) {
    final byName = a.medicineName.toLowerCase().compareTo(
      b.medicineName.toLowerCase(),
    );
    if (byName != 0) return byName;
    final aFirst = a.uniqueTimes.firstOrNull?.minutesOfDay ?? 0;
    final bFirst = b.uniqueTimes.firstOrNull?.minutesOfDay ?? 0;
    return aFirst.compareTo(bFirst);
  }

  /// "Amlodipin", "5 mg" → "amlodipin|5mg"
  static String _medicineKey(String name, String strength) =>
      '${name.trim().toLowerCase()}|'
      '${strength.replaceAll(RegExp(r'\s+'), '').toLowerCase()}';

  /// "Amlodipin 5 mg" → "amlodipin-5-mg"
  static String _slug(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  List<MedicationSchedule>? _decode(String saved) {
    try {
      return [
        for (final item in jsonDecode(saved) as List<dynamic>)
          MedicationSchedule.fromJson(item as Map<String, dynamic>),
      ];
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Data jadwal obat tidak terbaca: $error');
      return null;
    }
  }

  static String _encode(List<MedicationSchedule> schedules) =>
      jsonEncode([for (final schedule in schedules) schedule.toJson()]);

  Future<void> _save() async {
    await _prefs.setString(storageKey, _encode(_schedules));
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

  /// ID obat sengaja sama dengan data demo stok (D5) supaya langsung
  /// tersambung.
  List<MedicationSchedule> _demoSchedules() {
    final today = dateOnly(_clock());
    return [
      MedicationSchedule(
        id: 'sch-siti-amlo',
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipin',
        strength: '5 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(7, 0)],
        startDate: today.subtract(const Duration(days: 30)),
        endDate: today.add(const Duration(days: 60)),
        instruction: MealTiming.sesudahMakan.instruction,
        note: 'Obat tensi',
      ),
      MedicationSchedule(
        id: 'sch-siti-metformin',
        patientId: DemoIds.siti,
        medicineId: 'med-metformin',
        medicineName: 'Metformin',
        strength: '500 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(7, 0), MedicationTime(19, 0)],
        startDate: today.subtract(const Duration(days: 30)),
        endDate: today.add(const Duration(days: 60)),
        instruction: MealTiming.sesudahMakan.instruction,
        note: 'Obat gula darah',
      ),
      MedicationSchedule(
        id: 'sch-budi-glimepirid',
        patientId: DemoIds.budi,
        medicineId: 'med-glimepirid',
        medicineName: 'Glimepirid',
        strength: '2 mg',
        doseAmount: 1,
        doseUnit: 'tablet',
        times: const [MedicationTime(8, 0)],
        startDate: today.subtract(const Duration(days: 14)),
        endDate: today.add(const Duration(days: 30)),
        instruction: MealTiming.sebelumMakan.instruction,
        note: 'Diminum sebelum sarapan',
      ),
    ];
  }
}

/// Satu objek yang dipakai bersama oleh layar, pengingat (D3), dan stok (D5).
final medicationSchedules = MedicationScheduleService(
  remote: SupabaseMedicationScheduleRemote(),
);
