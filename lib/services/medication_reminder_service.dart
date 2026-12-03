import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/medication_reminder.dart';
import '../models/medication_schedule.dart';
import 'medication_schedule_service.dart';
import 'medication_schedule_source.dart';
import 'reminder_notification_gateway.dart';

/// Hasil satu kali penjadwalan ulang.
class ReminderSyncResult {
  const ReminderSyncResult({
    required this.scheduledCount,
    required this.supported,
    this.message,
  });

  /// Jumlah notifikasi (termasuk pengingat kedua) yang berhasil dijadwalkan.
  final int scheduledCount;

  /// False jika perangkat/browser tidak mendukung penjadwalan notifikasi.
  final bool supported;

  final String? message;
}

/// Service pengingat obat (fitur D3).
///
/// Tanggung jawab service ini hanya:
/// 1. Membaca jadwal obat dari D2 lewat [MedicationScheduleSource].
/// 2. Menjadwalkan notifikasi utama dan pengingat kedua 30 menit kemudian.
/// 3. Membatalkan / menjadwalkan ulang ketika jadwal berubah atau dosis
///    sudah ditangani.
///
/// Service ini **tidak** mencatat status diminum dan **tidak** mengurangi stok.
/// Keduanya terjadi setelah D4 mengonfirmasi dosis.
class MedicationReminderService extends ChangeNotifier {
  MedicationReminderService({
    MedicationScheduleSource? scheduleSource,
    ReminderNotificationGateway? gateway,
    DateTime Function()? clock,
    this.followUpDelay = const Duration(minutes: 30),
    this.horizonDays = 14,
    this.maxPendingNotifications = 56,
  }) : _scheduleSource = scheduleSource ?? medicationSchedules,
       _gateway = gateway ?? LocalNotificationGateway(),
       _clock = clock ?? DateTime.now;

  static const _pendingKey = 'medication_reminder_pending_v1';
  static const _nextIdKey = 'medication_reminder_next_id_v1';
  static const _unansweredKey = 'medication_reminder_unanswered_v1';
  static const _unansweredEventsKey =
      'medication_reminder_unanswered_events_v1';
  static const _handledKey = 'medication_reminder_handled_v1';
  static const _firstNotificationId = 42000;
  static const _maxRememberedUnanswered = 200;
  static const _maxRememberedHandled = 500;

  final MedicationScheduleSource _scheduleSource;
  final ReminderNotificationGateway _gateway;
  final DateTime Function() _clock;

  /// Jarak pengingat kedua dari jadwal utama.
  final Duration followUpDelay;

  /// Berapa hari ke depan notifikasi disiapkan. Aplikasi akan menyusun ulang
  /// setiap kali dibuka, jadi rentang ini tidak perlu terlalu panjang.
  final int horizonDays;

  /// Batas aman di bawah batas 64 notifikasi milik iOS.
  final int maxPendingNotifications;

  late SharedPreferences _prefs;
  List<ScheduledReminder> _pending = [];
  List<String> _unansweredKeys = [];
  List<UnansweredDose> _unansweredEvents = [];

  /// Dosis yang sudah ditangani D4 (diminum/dilewati). Disimpan supaya
  /// [syncAll] tidak memasang lagi pengingatnya saat aplikasi dibuka ulang
  /// atau jadwal D2 berubah.
  List<String> _handledDoseKeys = [];
  int _nextNotificationId = _firstNotificationId;
  bool _initialized = false;
  bool _ready = false;
  bool? _permissionGranted;
  bool _syncing = false;
  bool _resyncRequested = false;

  final _unansweredController = StreamController<UnansweredDose>.broadcast();

  /// Notifikasi yang sedang tercatat di aplikasi.
  List<ScheduledReminder> get pendingReminders => List.unmodifiable(
    _pending..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt)),
  );

  /// Notifikasi utama yang masih akan datang (tanpa pengingat kedua).
  List<ScheduledReminder> get upcomingPrimaryReminders =>
      _pending
          .where((reminder) => reminder.kind == ReminderKind.primary)
          .toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

  bool get isReady => _ready;
  bool get isSupported => _gateway.isSupported;

  /// `null` berarti izin belum pernah diminta pada sesi ini.
  bool? get permissionGranted => _permissionGranted;

  /// Event dosis yang mendapat dua pengingat tetapi belum dijawab.
  Stream<UnansweredDose> get unansweredReminders =>
      _unansweredController.stream;

  /// Daftar event yang sudah terdeteksi tetapi belum diproses D4.
  ///
  /// Stream di atas hanya menerima event saat ada pendengar. Daftar ini
  /// disimpan agar D4 tetap bisa membaca event yang terdeteksi saat aplikasi
  /// baru dibuka (sebelum D4 sempat berlangganan stream).
  List<UnansweredDose> get unansweredDoses =>
      List.unmodifiable(_unansweredEvents);

  Future<void> init({bool requestPermission = false}) async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    _loadSavedState();
    _initialized = true;

    _ready = await _gateway.initialize();
    if (requestPermission) {
      await requestPermissions(resync: false);
    }

    // Periksa dulu pengingat yang sudah lewat, sebelum syncAll membersihkan
    // daftar notifikasi lama.
    await checkUnanswered();
    if (_ready) {
      await syncAll();
    }
    notifyListeners();
  }

  /// Meminta izin notifikasi. Tidak pernah melempar error ke UI.
  Future<bool> requestPermissions({bool resync = true}) async {
    if (!_ready) {
      _permissionGranted = false;
      notifyListeners();
      return false;
    }
    final granted = await _gateway.requestPermissions();
    _permissionGranted = granted;
    notifyListeners();
    if (granted && resync) {
      await syncAll();
    }
    return granted;
  }

  /// Menyusun ulang seluruh notifikasi dari data jadwal terbaru.
  ///
  /// Notifikasi lama dibatalkan lebih dulu, lalu dibuat ulang. Cara ini
  /// memastikan perubahan jam atau penghapusan jadwal tidak meninggalkan
  /// notifikasi lama dan tidak membuat notifikasi ganda.
  ///
  /// Dosis yang sudah ditangani D4 tidak dijadwalkan lagi, dan pengingat
  /// yang sedang ditunda tetap dipertahankan.
  Future<ReminderSyncResult> syncAll({DateTime? now}) async {
    if (!_initialized) {
      await init();
    }
    if (!_ready) {
      return ReminderSyncResult(
        scheduledCount: 0,
        supported: _gateway.isSupported,
        message: _gateway.isSupported
            ? 'Layanan notifikasi belum siap.'
            : 'Penjadwalan notifikasi belum didukung di perangkat ini.',
      );
    }
    if (_syncing) {
      // Jadwal berubah saat penyusunan ulang masih berjalan. Ulangi setelah
      // selesai supaya perubahan terbaru tidak terlewat.
      _resyncRequested = true;
      return const ReminderSyncResult(scheduledCount: 0, supported: true);
    }

    _syncing = true;
    try {
      ReminderSyncResult result;
      do {
        _resyncRequested = false;
        result = await _rebuildReminders(now ?? _clock());
      } while (_resyncRequested);
      return result;
    } finally {
      _syncing = false;
    }
  }

  Future<ReminderSyncResult> _rebuildReminders(DateTime current) async {
    try {
      // Pengingat kedua yang sudah lewat dicatat dulu sebagai "belum dijawab"
      // sebelum daftar lama dibersihkan.
      await checkUnanswered(now: current);

      final scheduleIds = {
        for (final schedule in _scheduleSource.allSchedules) schedule.id,
      };
      final keptPostponed = _pending
          .where(
            (reminder) =>
                reminder.kind == ReminderKind.postponed &&
                reminder.scheduledAt.isAfter(current) &&
                scheduleIds.contains(reminder.scheduleId) &&
                !_handledDoseKeys.contains(reminder.doseKey),
          )
          .toList();
      final postponedKeys = {
        for (final reminder in keptPostponed) reminder.doseKey,
      };

      await _cancelTrackedNotifications();
      _pending = [];

      final drafts = <ScheduledReminder>[...keptPostponed];
      for (final schedule in _scheduleSource.allSchedules) {
        drafts.addAll(
          _draftsForSchedule(schedule, current, skipDoseKeys: postponedKeys),
        );
      }
      drafts.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      // Jaga batas iOS. Notifikasi yang paling dekat diprioritaskan.
      if (drafts.length > maxPendingNotifications) {
        drafts.removeRange(maxPendingNotifications, drafts.length);
      }

      var scheduled = 0;
      for (final draft in drafts) {
        final reminder = _withNextId(draft);
        final ok = await _gateway.schedule(
          id: reminder.notificationId,
          title: reminder.title,
          body: reminder.body,
          scheduledAt: reminder.scheduledAt,
          payload: reminder.doseKey,
        );
        if (!ok) continue;
        _pending.add(reminder);
        scheduled++;
      }

      await _saveSavedState();
      notifyListeners();
      return ReminderSyncResult(scheduledCount: scheduled, supported: true);
    } catch (error) {
      // Jadwal dari D2 atau plugin bisa gagal; jangan sampai membuat layar
      // pasien ikut crash.
      debugPrint('Gagal menyusun ulang pengingat: $error');
      return const ReminderSyncResult(
        scheduledCount: 0,
        supported: true,
        message: 'Pengingat belum bisa dijadwalkan ulang. Coba lagi nanti.',
      );
    }
  }

  /// Membatalkan pengingat ketika D4 menyatakan dosis sudah diminum.
  ///
  /// [scheduledAt] adalah jam dosis menurut jadwal D2. Pengingat kedua yang
  /// jadwalnya 30 menit setelah jam tersebut ikut dibatalkan.
  Future<bool> cancelForTakenDose({
    required String patientId,
    required String medicineId,
    required DateTime scheduledAt,
    String? doseRecordId,
  }) async {
    final doseKey = _resolveDoseKey(
      patientId: patientId,
      medicineId: medicineId,
      scheduledAt: scheduledAt,
    );
    final matches = _pending.where((reminder) {
      if (doseKey != null) return reminder.doseKey == doseKey;
      if (reminder.patientId != patientId ||
          reminder.medicineId != medicineId) {
        return false;
      }
      // Cadangan jika jadwal sudah berubah: cocokkan waktu dalam satu jendela
      // pengingat.
      final difference = reminder.scheduledAt
          .difference(scheduledAt)
          .inMinutes
          .abs();
      return difference <= followUpDelay.inMinutes + 1;
    }).toList();

    _markHandled({
      ?doseKey,
      for (final reminder in matches) reminder.doseKey,
    });
    return _cancelReminders(matches, alwaysSave: true);
  }

  /// Membatalkan satu dosis berdasarkan kunci yang diberikan D4.
  ///
  /// Dosis ini dianggap sudah ditangani, jadi tidak dijadwalkan lagi oleh
  /// [syncAll].
  Future<bool> cancelDoseKey(String doseKey) {
    _markHandled({doseKey});
    return _cancelReminders(
      _pending.where((reminder) => reminder.doseKey == doseKey).toList(),
      alwaysSave: true,
    );
  }

  /// Menunda dosis: pengingat lama dibatalkan lalu dibuat satu pengingat baru
  /// 30 menit dari sekarang.
  Future<bool> postponeDose({
    required String patientId,
    required String medicineId,
    required DateTime scheduledAt,
    Duration? delay,
  }) async {
    final schedule = _scheduleForDose(patientId, medicineId, scheduledAt);
    if (schedule == null || !_ready) return false;

    final doseKey = schedule.doseKeyFor(scheduledAt);
    await _cancelReminders(
      _pending.where((reminder) => reminder.doseKey == doseKey).toList(),
    );

    final newTime = _clock().add(delay ?? followUpDelay);
    final draft = ScheduledReminder(
      notificationId: 0,
      doseKey: doseKey,
      patientId: schedule.patientId,
      scheduleId: schedule.id,
      medicineId: schedule.medicineId,
      medicineName: schedule.medicineName,
      strength: schedule.strength,
      doseAmount: schedule.doseAmount,
      doseUnit: schedule.doseUnit,
      instruction: schedule.instruction,
      scheduledAt: newTime,
      kind: ReminderKind.postponed,
    );
    final reminder = _withNextId(draft);
    final ok = await _gateway.schedule(
      id: reminder.notificationId,
      title: reminder.title,
      body: reminder.body,
      scheduledAt: reminder.scheduledAt,
      payload: reminder.doseKey,
    );
    if (!ok) return false;

    _pending.add(reminder);
    await _saveSavedState();
    notifyListeners();
    return true;
  }

  /// Dipakai D2 setelah jadwal diubah: notifikasi lama dihapus, jadwal baru
  /// langsung dipasang.
  Future<void> updateSchedule(MedicationSchedule schedule) async {
    if (!_ready) return;
    await cancelForSchedule(schedule.id);
    final drafts = _draftsForSchedule(schedule, _clock());
    for (final draft in drafts) {
      final reminder = _withNextId(draft);
      final ok = await _gateway.schedule(
        id: reminder.notificationId,
        title: reminder.title,
        body: reminder.body,
        scheduledAt: reminder.scheduledAt,
        payload: reminder.doseKey,
      );
      if (ok) _pending.add(reminder);
    }
    await _saveSavedState();
    notifyListeners();
  }

  /// Membatalkan semua pengingat milik satu jadwal (misalnya jadwal dihapus).
  Future<void> cancelForSchedule(String scheduleId) async {
    await _cancelReminders(
      _pending.where((reminder) => reminder.scheduleId == scheduleId).toList(),
    );
  }

  /// Membatalkan semua notifikasi yang dicatat service ini.
  ///
  /// Sengaja tidak memakai `cancelAll()` milik plugin karena notifikasi fitur
  /// lain (misalnya jadwal kontrol D6) tidak boleh ikut terhapus.
  Future<void> cancelAll() => _cancelReminders(List.of(_pending));

  /// Mendeteksi dosis yang sudah mendapat pengingat kedua tetapi belum
  /// dijawab. Event hanya dikirim satu kali untuk setiap dosis.
  Future<List<UnansweredDose>> checkUnanswered({DateTime? now}) async {
    final current = now ?? _clock();
    final events = <UnansweredDose>[];

    for (final reminder in _pending) {
      if (!reminder.isFollowUp) continue;
      if (reminder.scheduledAt.isAfter(current)) continue;
      if (_unansweredKeys.contains(reminder.doseKey)) continue;

      _unansweredKeys.add(reminder.doseKey);
      final event = UnansweredDose(
        doseKey: reminder.doseKey,
        patientId: reminder.patientId,
        scheduleId: reminder.scheduleId,
        medicineId: reminder.medicineId,
        medicineName: reminder.medicineName,
        scheduledAt: reminder.scheduledAt,
      );
      events.add(event);
      _unansweredEvents.add(event);
      _unansweredController.add(event);
    }

    if (events.isNotEmpty) {
      if (_unansweredKeys.length > _maxRememberedUnanswered) {
        _unansweredKeys = _unansweredKeys.sublist(
          _unansweredKeys.length - _maxRememberedUnanswered,
        );
      }
      if (_unansweredEvents.length > _maxRememberedUnanswered) {
        _unansweredEvents = _unansweredEvents.sublist(
          _unansweredEvents.length - _maxRememberedUnanswered,
        );
      }
      await _saveSavedState();
      notifyListeners();
    }
    return events;
  }

  /// Menandai event "belum dijawab" sudah diproses oleh D4.
  ///
  /// D4 memanggil method ini setelah mencatat dosis sebagai terlewat.
  Future<void> acknowledgeUnanswered(String doseKey) async {
    final before = _unansweredEvents.length;
    _unansweredEvents.removeWhere((event) => event.doseKey == doseKey);
    if (_unansweredEvents.length == before) return;
    await _saveSavedState();
    notifyListeners();
  }

  /// Daftar pengingat utama milik satu pasien, untuk ditampilkan di UI.
  List<ScheduledReminder> upcomingFor(String patientId) =>
      _pending
          .where(
            (reminder) =>
                reminder.patientId == patientId &&
                reminder.kind == ReminderKind.primary,
          )
          .toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

  // ---------------- Bantuan internal ----------------

  /// Membuat notifikasi utama dan pengingat kedua untuk satu jadwal.
  List<ScheduledReminder> _draftsForSchedule(
    MedicationSchedule schedule,
    DateTime now, {
    Set<String> skipDoseKeys = const {},
  }) {
    final horizonEnd = now.add(Duration(days: horizonDays));
    // Mulai sedikit lebih awal agar pengingat kedua untuk dosis yang baru
    // lewat tetap bisa dijadwalkan.
    final occurrences = schedule.occurrencesBetween(
      now.subtract(followUpDelay),
      horizonEnd,
    );

    final drafts = <ScheduledReminder>[];
    final seen = <String>{};
    for (final occurrence in occurrences) {
      final doseKey = schedule.doseKeyFor(occurrence);
      // Sudah diminum/dilewati, atau sedang ditunda: jangan diingatkan lagi.
      if (_handledDoseKeys.contains(doseKey) ||
          skipDoseKeys.contains(doseKey)) {
        continue;
      }

      if (occurrence.isAfter(now)) {
        final primary = _draftFor(
          schedule,
          occurrence,
          doseKey,
          ReminderKind.primary,
        );
        if (seen.add('$doseKey#primary')) drafts.add(primary);
      }

      final followUpTime = occurrence.add(followUpDelay);
      if (followUpTime.isAfter(now) && !followUpTime.isAfter(horizonEnd)) {
        final followUp = _draftFor(
          schedule,
          followUpTime,
          doseKey,
          ReminderKind.followUp,
        );
        if (seen.add('$doseKey#followUp')) drafts.add(followUp);
      }
    }
    return drafts;
  }

  ScheduledReminder _draftFor(
    MedicationSchedule schedule,
    DateTime scheduledAt,
    String doseKey,
    ReminderKind kind,
  ) => ScheduledReminder(
    notificationId: 0,
    doseKey: doseKey,
    patientId: schedule.patientId,
    scheduleId: schedule.id,
    medicineId: schedule.medicineId,
    medicineName: schedule.medicineName,
    strength: schedule.strength,
    doseAmount: schedule.doseAmount,
    doseUnit: schedule.doseUnit,
    instruction: schedule.instruction,
    scheduledAt: scheduledAt,
    kind: kind,
  );

  ScheduledReminder _withNextId(ScheduledReminder draft) {
    final id = _nextNotificationId;
    _nextNotificationId++;
    if (_nextNotificationId > 0x7FFFFFFF) {
      _nextNotificationId = _firstNotificationId;
    }
    return ScheduledReminder(
      notificationId: id,
      doseKey: draft.doseKey,
      patientId: draft.patientId,
      scheduleId: draft.scheduleId,
      medicineId: draft.medicineId,
      medicineName: draft.medicineName,
      strength: draft.strength,
      doseAmount: draft.doseAmount,
      doseUnit: draft.doseUnit,
      instruction: draft.instruction,
      scheduledAt: draft.scheduledAt,
      kind: draft.kind,
    );
  }

  MedicationSchedule? _scheduleForDose(
    String patientId,
    String medicineId,
    DateTime occurrence,
  ) {
    for (final schedule in _scheduleSource.schedulesFor(patientId)) {
      if (schedule.medicineId != medicineId) continue;
      for (final time in schedule.uniqueTimes) {
        final candidate = time.onDate(occurrence);
        if (candidate.year == occurrence.year &&
            candidate.month == occurrence.month &&
            candidate.day == occurrence.day &&
            candidate.hour == occurrence.hour &&
            candidate.minute == occurrence.minute) {
          return schedule;
        }
      }
    }
    return null;
  }

  String? _resolveDoseKey({
    required String patientId,
    required String medicineId,
    required DateTime scheduledAt,
  }) {
    final schedule = _scheduleForDose(patientId, medicineId, scheduledAt);
    if (schedule == null) return null;
    // Buang detik/milidetik supaya kunci tetap sama dengan yang dibuat D3.
    final normalized = DateTime(
      scheduledAt.year,
      scheduledAt.month,
      scheduledAt.day,
      scheduledAt.hour,
      scheduledAt.minute,
    );
    return schedule.doseKeyFor(normalized);
  }

  void _markHandled(Set<String> doseKeys) {
    for (final doseKey in doseKeys) {
      if (!_handledDoseKeys.contains(doseKey)) _handledDoseKeys.add(doseKey);
    }
    if (_handledDoseKeys.length > _maxRememberedHandled) {
      _handledDoseKeys = _handledDoseKeys.sublist(
        _handledDoseKeys.length - _maxRememberedHandled,
      );
    }
  }

  Future<bool> _cancelReminders(
    List<ScheduledReminder> reminders, {
    bool alwaysSave = false,
  }) async {
    if (reminders.isEmpty) {
      if (alwaysSave && _initialized) await _saveSavedState();
      return false;
    }
    for (final reminder in reminders) {
      await _gateway.cancel(reminder.notificationId);
      _pending.removeWhere(
        (item) => item.notificationId == reminder.notificationId,
      );
    }
    await _saveSavedState();
    notifyListeners();
    return true;
  }

  Future<void> _cancelTrackedNotifications() async {
    for (final reminder in _pending) {
      await _gateway.cancel(reminder.notificationId);
    }
  }

  void _loadSavedState() {
    try {
      final saved = _prefs.getString(_pendingKey);
      if (saved != null) {
        _pending = [
          for (final item in jsonDecode(saved) as List<dynamic>)
            ScheduledReminder.fromJson(item as Map<String, dynamic>),
        ];
      }
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Data pengingat lama tidak terbaca: $error');
      _pending = [];
    }

    _nextNotificationId = _prefs.getInt(_nextIdKey) ?? _firstNotificationId;

    try {
      final saved = _prefs.getString(_unansweredKey);
      if (saved != null) {
        _unansweredKeys = [
          for (final item in jsonDecode(saved) as List<dynamic>) item as String,
        ];
      }
    } catch (error) {
      debugPrint('Data pengingat belum dijawab tidak terbaca: $error');
      _unansweredKeys = [];
    }

    try {
      final saved = _prefs.getString(_handledKey);
      if (saved != null) {
        _handledDoseKeys = [
          for (final item in jsonDecode(saved) as List<dynamic>) item as String,
        ];
      }
    } catch (error) {
      debugPrint('Daftar dosis yang sudah ditangani tidak terbaca: $error');
      _handledDoseKeys = [];
    }

    try {
      final saved = _prefs.getString(_unansweredEventsKey);
      if (saved != null) {
        _unansweredEvents = [
          for (final item in jsonDecode(saved) as List<dynamic>)
            UnansweredDose.fromJson(item as Map<String, dynamic>),
        ];
      }
    } catch (error) {
      debugPrint('Daftar event pengingat tidak terbaca: $error');
      _unansweredEvents = [];
    }
  }

  Future<void> _saveSavedState() async {
    await _prefs.setString(
      _pendingKey,
      jsonEncode([for (final reminder in _pending) reminder.toJson()]),
    );
    await _prefs.setInt(_nextIdKey, _nextNotificationId);
    await _prefs.setString(_unansweredKey, jsonEncode(_unansweredKeys));
    await _prefs.setString(_handledKey, jsonEncode(_handledDoseKeys));
    await _prefs.setString(
      _unansweredEventsKey,
      jsonEncode([for (final event in _unansweredEvents) event.toJson()]),
    );
  }

  @override
  void dispose() {
    _unansweredController.close();
    super.dispose();
  }
}

/// Satu objek yang dipakai bersama oleh main, layar, dan integrasi D4.
final medicationReminders = MedicationReminderService();
