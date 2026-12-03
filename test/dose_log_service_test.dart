import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/dose_record.dart';
import 'package:rawat_bareng/models/medication_reminder.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/dose_log_service.dart';
import 'package:rawat_bareng/services/medication_reminder_service.dart';
import 'package:rawat_bareng/services/medicine_stock_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medication.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Catat minum (D4)', () {
    late DateTime now;
    late InMemoryMedicationScheduleSource source;
    late FakeNotificationGateway gateway;
    late MedicationReminderService reminders;
    late MedicineStockService stocks;

    final schedule = testSchedule(
      startDate: DateTime(2026, 5, 1),
      endDate: DateTime(2026, 5, 10),
    );
    final dose = ScheduledDose(
      schedule: schedule,
      time: DateTime(2026, 5, 1, 7),
    );

    Future<DoseLogService> createLog() async {
      final log = DoseLogService(
        scheduleSource: source,
        reminderService: reminders,
        stockService: stocks,
        clock: () => now,
      );
      await log.init();
      return log;
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 5, 1, 6);
      source = InMemoryMedicationScheduleSource([schedule]);
      gateway = FakeNotificationGateway();
      reminders = MedicationReminderService(
        scheduleSource: source,
        gateway: gateway,
        clock: () => now,
        horizonDays: 1,
      );
      await reminders.init();
      stocks = MedicineStockService(scheduleSource: source, clock: () => now);
      await stocks.init();
    });

    int quantity() => stocks.stockOf('siti', 'med-amlodipin')!.quantity;

    bool hasReminder() =>
        reminders.pendingReminders.any((r) => r.doseKey == dose.doseKey);

    test('sudah minum: tercatat, stok berkurang, pengingat batal', () async {
      final log = await createLog();
      final before = quantity();
      now = DateTime(2026, 5, 1, 7, 5);

      final result = await log.markTaken(dose);

      expect(result.isSaved, isTrue);
      expect(result.stockStatus, StockConsumptionStatus.reduced);
      expect(log.statusOf(dose.doseKey), DoseStatus.sudah);
      expect(log.recordFor(dose.doseKey)!.recordedAt, now);
      expect(quantity(), before - 1);
      expect(hasReminder(), isFalse);
    });

    test('tekan sudah dua kali tidak mengurangi stok dua kali', () async {
      final log = await createLog();
      final before = quantity();
      now = DateTime(2026, 5, 1, 7);

      final results = await Future.wait([
        log.markTaken(dose),
        log.markTaken(dose),
      ]);

      expect(results.where((r) => r.isSaved), hasLength(1));
      expect(quantity(), before - 1);
    });

    test('tunda: pengingat baru 30 menit, stok tetap', () async {
      final log = await createLog();
      final before = quantity();
      now = DateTime(2026, 5, 1, 7, 5);

      final result = await log.postpone(dose);

      expect(result.reminderScheduled, isTrue);
      expect(log.statusOf(dose.doseKey), DoseStatus.ditunda);
      final pending = reminders.pendingReminders.singleWhere(
        (r) => r.doseKey == dose.doseKey,
      );
      expect(pending.kind, ReminderKind.postponed);
      expect(pending.scheduledAt, DateTime(2026, 5, 1, 7, 35));
      expect(quantity(), before);
    });

    test('tunda ditolak sebelum jamnya dan setelah tiga kali', () async {
      final log = await createLog();

      expect((await log.postpone(dose)).status, DoseActionStatus.tooEarly);

      now = DateTime(2026, 5, 1, 7);
      for (var i = 0; i < 3; i++) {
        expect((await log.postpone(dose)).isSaved, isTrue);
      }
      expect((await log.postpone(dose)).status, DoseActionStatus.postponeLimit);
    });

    test('lewati: tercatat, stok tetap, pengingat batal', () async {
      final log = await createLog();
      final before = quantity();
      now = DateTime(2026, 5, 1, 7);

      await log.skip(dose);

      expect(log.statusOf(dose.doseKey), DoseStatus.dilewati);
      expect(quantity(), before);
      expect(hasReminder(), isFalse);
    });

    test('tanpa jawaban 60 menit ditandai terlewat satu kali', () async {
      final log = await createLog();

      now = DateTime(2026, 5, 1, 7, 59);
      expect(await log.sweep(), isEmpty);

      now = DateTime(2026, 5, 1, 8);
      expect(await log.sweep(), hasLength(1));
      expect(await log.sweep(), isEmpty);
      expect(log.statusOf(dose.doseKey), DoseStatus.terlewat);
      expect(reminders.unansweredDoses, isEmpty);
    });

    test('dosis ditunda dihitung dari waktu tunda', () async {
      final log = await createLog();
      now = DateTime(2026, 5, 1, 7, 10);
      await log.postpone(dose);

      now = DateTime(2026, 5, 1, 8, 30);
      expect(await log.sweep(), isEmpty);
      now = DateTime(2026, 5, 1, 8, 40);
      expect(await log.sweep(), hasLength(1));
    });

    test('dosis terlewat bisa dikoreksi menjadi sudah', () async {
      final log = await createLog();
      final before = quantity();
      now = DateTime(2026, 5, 1, 9);
      await log.sweep();

      await log.markTaken(dose);

      expect(log.statusOf(dose.doseKey), DoseStatus.sudah);
      expect(quantity(), before - 1);
    });

    test('jam yang lewat sebelum dipantau tidak dianggap terlewat', () async {
      now = DateTime(2026, 5, 1, 15);
      final log = await createLog();

      expect(await log.sweep(), isEmpty);
      expect(log.statusOf(dose.doseKey), DoseStatus.belum);
    });

    test('dosis terlewat tetap ditemukan setelah aplikasi ditutup', () async {
      await createLog();
      now = DateTime(2026, 5, 3, 6);

      final reopened = await createLog();

      expect(reopened.recordsOf('siti'), hasLength(2));
      expect(reopened.adherenceOf('siti').percent, 0);
    });

    test('catatan tersimpan dan kepatuhan dihitung', () async {
      final log = await createLog();
      now = DateTime(2026, 5, 1, 7);
      await log.markTaken(dose);
      now = DateTime(2026, 5, 2, 7);
      await log.skip(
        ScheduledDose(schedule: schedule, time: DateTime(2026, 5, 2, 7)),
      );

      final reopened = await createLog();

      expect(reopened.statusOf(dose.doseKey), DoseStatus.sudah);
      expect(reopened.adherenceOf('siti').percent, 50);
      expect(reopened.recordsOf('budi'), isEmpty);
    });
  });
}
