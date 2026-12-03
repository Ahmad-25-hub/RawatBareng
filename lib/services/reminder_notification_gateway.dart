import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Pintu penghubung antara service pengingat dan plugin notifikasi.
///
/// Dipisahkan menjadi interface supaya unit test bisa memakai gateway palsu
/// tanpa memanggil plugin Android/iOS yang sesungguhnya.
abstract class ReminderNotificationGateway {
  /// Apakah perangkat ini mendukung penjadwalan notifikasi lokal.
  bool get isSupported;

  /// Menyiapkan plugin dan zona waktu. Mengembalikan false jika gagal.
  Future<bool> initialize();

  /// Meminta izin notifikasi. Penolakan bukan error, cukup mengembalikan false.
  Future<bool> requestPermissions();

  /// Menjadwalkan satu notifikasi. Mengembalikan false jika gagal.
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  });

  /// Membatalkan notifikasi dengan [id].
  Future<void> cancel(int id);
}

/// Implementasi nyata memakai flutter_local_notifications + timezone.
class LocalNotificationGateway implements ReminderNotificationGateway {
  LocalNotificationGateway({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  /// Android dan iOS punya penjadwalan lokal. Web hanya bisa menampilkan
  /// notifikasi langsung, tidak bisa menjadwalkan, jadi dianggap tidak didukung
  /// untuk pengingat obat otomatis.
  @override
  bool get isSupported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  Future<bool> initialize() async {
    if (!isSupported) return false;
    if (_initialized) return true;

    try {
      await _prepareTimezone();

      const androidSettings = AndroidInitializationSettings(
        'ic_stat_medication',
      );
      const darwinSettings = DarwinInitializationSettings(
        // Izin diminta terpisah lewat requestPermissions(), supaya tidak
        // muncul dialog saat aplikasi baru dibuka.
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        defaultPresentAlert: true,
        defaultPresentBadge: true,
        defaultPresentSound: true,
      );

      final result = await _plugin.initialize(
        settings: const InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
          macOS: darwinSettings,
        ),
      );
      _initialized = result ?? false;
      return _initialized;
    } catch (error) {
      debugPrint('Gagal menyiapkan notifikasi lokal: $error');
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    if (!_initialized) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await android?.requestNotificationsPermission();
        // Izin alarm tepat (SCHEDULE_EXACT_ALARM) tidak diminta otomatis
        // karena membuka layar pengaturan. Jika belum diberikan, jadwal tetap
        // dibuat memakai mode inexact sebagai cadangan.
        return granted ?? true;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (error) {
      // Termasuk kasus pengguna menolak izin: aplikasi harus tetap jalan.
      debugPrint('Izin notifikasi tidak diberikan: $error');
      return false;
    }
  }

  @override
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    if (!_initialized) return false;
    final scheduledDate = tz.TZDateTime.from(scheduledAt, tz.local);
    if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) return false;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'medication_reminders',
        'Pengingat obat',
        channelDescription: 'Notifikasi jadwal minum obat RawatBareng',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        audioAttributesUsage: AudioAttributesUsage.notification,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        threadIdentifier: 'medication_reminders',
      ),
    );

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
      return true;
    } on PlatformException catch (error) {
      // Sebagian HP Android tidak mengizinkan exact alarm. Pengingat tetap
      // dijadwalkan dengan waktu perkiraan agar pasien tidak kehilangan fitur.
      debugPrint('Exact alarm gagal, memakai jadwal inexact: $error');
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
        return true;
      } catch (fallbackError) {
        debugPrint('Gagal menjadwalkan notifikasi: $fallbackError');
        return false;
      }
    } catch (error) {
      debugPrint('Gagal menjadwalkan notifikasi: $error');
      return false;
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (error) {
      debugPrint('Gagal membatalkan notifikasi $id: $error');
    }
  }

  /// Menyiapkan database zona waktu dan memakai zona perangkat.
  ///
  /// `TZDateTime.from` tetap mempertahankan waktu absolut walaupun zona
  /// perangkat gagal dibaca, sehingga notifikasi tidak mundur beberapa jam.
  Future<void> _prepareTimezone() async {
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (error) {
      debugPrint(
        'Zona waktu perangkat tidak terbaca, memakai zona bawaan: $error',
      );
    }
  }
}
