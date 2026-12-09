import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/medication_reminder.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/medication_reminder_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medication.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Pengingat obat (D3)', () {
    final now = DateTime(2026, 5, 1, 6, 0);
    final start = DateTime(2026, 5, 1);
    final end = DateTime(2026, 5, 10);

    MedicationSchedule defaultSchedule() =>
        testSchedule(startDate: start, endDate: end);

    test(
      'menjadwalkan notifikasi utama dan pengingat kedua 30 menit',
      () async {
        final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
        final gateway = FakeNotificationGateway();
        final service = MedicationReminderService(
          scheduleSource: source,
          gateway: gateway,
          clock: () => now,
          horizonDays: 1,
        );

        await service.init();

        expect(gateway.initialized, isTrue);
        expect(gateway.scheduled, hasLength(2));

        final reminders = service.pendingReminders;
        final primary = reminders.firstWhere(
          (reminder) => reminder.kind == ReminderKind.primary,
        );
        final followUp = reminders.firstWhere(
          (reminder) => reminder.kind == ReminderKind.followUp,
        );

        expect(primary.scheduledAt, DateTime(2026, 5, 1, 7, 0));
        expect(
          followUp.scheduledAt,
          primary.scheduledAt.add(const Duration(minutes: 30)),
        );
        expect(followUp.doseKey, primary.doseKey);
      },
    );

    test('tidak membuat notifikasi ganda saat dijadwalkan ulang', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init();
      await service.syncAll();

      expect(gateway.scheduled, hasLength(2));
      expect(service.pendingReminders, hasLength(2));
      expect(
        service.pendingReminders.map((reminder) => reminder.doseKey).toSet(),
        hasLength(1),
      );
    });

    test('pengingat dapat dibatalkan ketika dosis sudah ditangani', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init();
      final doseKey = service.pendingReminders.first.doseKey;
      final cancelled = await service.cancelDoseKey(doseKey);

      expect(cancelled, isTrue);
      expect(service.pendingReminders, isEmpty);
      expect(gateway.scheduled, isEmpty);
    });

    test('tidak menjadwalkan pengingat setelah tanggal selesai obat', () async {
      final source = InMemoryMedicationScheduleSource([
        testSchedule(
          id: 'sch-selesai',
          startDate: DateTime(2026, 4, 20),
          endDate: DateTime(2026, 4, 30),
          times: const [MedicationTime(7, 0)],
        ),
      ]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 7,
      );

      await service.init();

      expect(gateway.scheduled, isEmpty);
      expect(service.pendingReminders, isEmpty);
    });

    test('jadwal yang berubah menghapus notifikasi lama', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init();
      final oldIds = gateway.scheduled.keys.toSet();
      final newSchedule = testSchedule(
        times: const [MedicationTime(8, 0)],
        startDate: start,
        endDate: end,
      );

      await service.updateSchedule(newSchedule);

      expect(gateway.cancelledIds, containsAll(oldIds));
      expect(
        gateway.scheduled.values.every(
          (notification) => notification.scheduledAt.hour == 8,
        ),
        isTrue,
      );
      expect(service.pendingReminders, hasLength(2));
    });

    test('penolakan izin tidak membuat aplikasi crash', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway(permissionResult: false);
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init(requestPermission: true);

      expect(gateway.permissionRequested, isTrue);
      expect(service.permissionGranted, isFalse);
      expect(service.pendingReminders, hasLength(2));
    });

    test('menunda dosis membuat pengingat baru 30 menit kemudian', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => DateTime(2026, 5, 1, 6, 55),
        horizonDays: 1,
      );

      await service.init();
      final postponed = await service.postponeDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        scheduledAt: DateTime(2026, 5, 1, 7, 0),
      );

      expect(postponed, isTrue);
      expect(service.pendingReminders, hasLength(1));
      expect(service.pendingReminders.single.kind, ReminderKind.postponed);
      expect(
        service.pendingReminders.single.scheduledAt,
        DateTime(2026, 5, 1, 7, 25),
      );
    });

    test('event dosis belum dijawab hanya dikirim sekali', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      var currentTime = now;
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => currentTime,
        horizonDays: 1,
      );

      await service.init();
      final events = <UnansweredDose>[];
      final subscription = service.unansweredReminders.listen(events.add);

      currentTime = DateTime(2026, 5, 1, 7, 31);
      final firstCheck = await service.checkUnanswered();
      final secondCheck = await service.checkUnanswered();
      await Future<void>.delayed(Duration.zero);

      expect(firstCheck, hasLength(1));
      expect(secondCheck, isEmpty);
      expect(events, hasLength(1));
      expect(firstCheck.single.medicineName, 'Amlodipin');
      expect(service.unansweredDoses, hasLength(1));

      await service.acknowledgeUnanswered(firstCheck.single.doseKey);
      expect(service.unansweredDoses, isEmpty);
      await subscription.cancel();
    });

    test('perangkat tanpa dukungan notifikasi tidak crash', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway(supported: false);
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init();
      final result = await service.syncAll();

      expect(service.isSupported, isFalse);
      expect(service.isReady, isFalse);
      expect(result.supported, isFalse);
      expect(service.pendingReminders, isEmpty);
    });

    test(
      'dosis yang sudah diminum tidak dijadwalkan ulang saat aplikasi dibuka lagi',
      () async {
        final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
        final gateway = FakeNotificationGateway();
        MedicationReminderService create() => MedicationReminderService(
          scheduleSource: source,
          gateway: gateway,
          clock: () => DateTime(2026, 5, 1, 6, 50),
          horizonDays: 1,
        );

        final service = create();
        await service.init();
        expect(service.pendingReminders, hasLength(2));

        // Diminum lebih awal, sebelum jam 07.00.
        await service.cancelForTakenDose(
          patientId: DemoIds.siti,
          medicineId: 'med-amlodipin',
          scheduledAt: DateTime(2026, 5, 1, 7, 0),
          doseRecordId: 'dose-1',
        );
        await service.syncAll();
        expect(service.pendingReminders, isEmpty);

        // Aplikasi ditutup lalu dibuka lagi.
        final reopened = create();
        await reopened.init();
        expect(reopened.pendingReminders, isEmpty);
        expect(gateway.scheduled, isEmpty);
      },
    );

    test('dosis yang dilewati lewat doseKey tidak dijadwalkan ulang', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );

      await service.init();
      await service.cancelDoseKey(service.pendingReminders.first.doseKey);
      await service.syncAll();

      expect(service.pendingReminders, isEmpty);
    });

    test('pengingat yang ditunda tetap ada setelah disusun ulang', () async {
      final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
      final gateway = FakeNotificationGateway();
      final service = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => DateTime(2026, 5, 1, 6, 55),
        horizonDays: 1,
      );

      await service.init();
      await service.postponeDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        scheduledAt: DateTime(2026, 5, 1, 7, 0),
      );
      await service.syncAll();

      final pending = service.pendingReminders;
      expect(pending, hasLength(1));
      expect(pending.single.kind, ReminderKind.postponed);
      expect(pending.single.scheduledAt, DateTime(2026, 5, 1, 7, 25));
      expect(gateway.scheduled, hasLength(1));
    });

    test(
      'pengingat kedua yang sudah lewat tetap dilaporkan saat disusun ulang',
      () async {
        final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
        final gateway = FakeNotificationGateway();
        var currentTime = now;
        final service = MedicationReminderService(
          scheduleSource: source,
          gateway: gateway,
          clock: () => currentTime,
          horizonDays: 1,
        );

        await service.init();
        currentTime = DateTime(2026, 5, 1, 7, 31);
        // Misalnya jadwal D2 berubah dan pengingat disusun ulang.
        await service.syncAll();

        expect(service.unansweredDoses, hasLength(1));
        expect(service.unansweredDoses.single.medicineName, 'Amlodipin');
      },
    );

    test(
      'jadwal yang berubah saat penyusunan ulang berjalan tetap diterapkan',
      () async {
        final source = InMemoryMedicationScheduleSource([defaultSchedule()]);
        final gateway = _PausableGateway();
        final service = MedicationReminderService(
          scheduleSource: source,
          gateway: gateway,
          clock: () => now,
          horizonDays: 1,
        );
        await service.init();

        // Penyusunan ulang pertama tertahan di tengah jalan...
        final gate = gateway.pause = Completer<void>();
        final first = service.syncAll();
        await Future<void>.delayed(Duration.zero);

        // ...lalu pasien mengubah jam minum menjadi 08.00.
        source.replaceAll([
          testSchedule(
            times: const [MedicationTime(8, 0)],
            startDate: start,
            endDate: end,
          ),
        ]);
        await service.syncAll();
        gate.complete();
        await first;

        expect(
          service.pendingReminders.map((r) => r.scheduledAt.hour).toSet(),
          {8},
        );
        expect(
          gateway.scheduled.values.map((n) => n.scheduledAt.hour).toSet(),
          {8},
        );
      },
    );
  });
}

/// Gateway palsu yang bisa ditahan sekali saat menjadwalkan, untuk meniru
/// penyusunan ulang yang masih berjalan.
class _PausableGateway extends FakeNotificationGateway {
  Completer<void>? pause;

  @override
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    final gate = pause;
    if (gate != null) {
      pause = null;
      await gate.future;
    }
    return super.schedule(
      id: id,
      title: title,
      body: body,
      scheduledAt: scheduledAt,
      payload: payload,
    );
  }
}
