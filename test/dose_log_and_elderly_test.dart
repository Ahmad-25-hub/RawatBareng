import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/dose_log_service.dart';
import 'package:rawat_bareng/services/elderly_mode_service.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:rawat_bareng/services/voice_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Jadwal demo D2: Siti minum Amlodipin 07.00 dan Metformin 07.00 + 19.00.
  var now = DateTime(2026, 5, 10, 7, 30);
  late MedicationScheduleService schedules;

  Future<DoseLogService> newService() async {
    final service = DoseLogService(schedules: schedules, clock: () => now);
    await service.init();
    return service;
  }

  ScheduledDose doseAt(int hour, String scheduleId) => schedules
      .dosesOn(DemoIds.siti, now)
      .firstWhere((d) => d.time.hour == hour && d.schedule.id == scheduleId);

  setUp(() async {
    now = DateTime(2026, 5, 10, 7, 30);
    // Catatan minum kosong supaya data demo tidak ikut dihitung.
    SharedPreferences.setMockInitialValues({DoseLogService.storageKey: '[]'});
    schedules = MedicationScheduleService(clock: () => now);
    await schedules.init();
  });

  group('Catat minum (D4)', () {
    test('dosis menjadi terlewat 1 jam setelah jamnya jika belum dijawab', () async {
      final logs = await newService();
      final amlo = doseAt(7, 'sch-siti-amlo');

      expect(logs.statusOf(amlo), DoseStatus.belum);
      now = DateTime(2026, 5, 10, 8, 1);
      expect(logs.statusOf(amlo), DoseStatus.terlewat);
    });

    test('dosis yang ditunda diberi waktu 1 jam lagi sejak ditunda', () async {
      final logs = await newService();
      final amlo = doseAt(7, 'sch-siti-amlo');

      now = DateTime(2026, 5, 10, 7, 50);
      await logs.record(amlo, DoseStatus.ditunda);
      now = DateTime(2026, 5, 10, 8, 30);
      expect(logs.statusOf(amlo), DoseStatus.ditunda);
      now = DateTime(2026, 5, 10, 8, 51);
      expect(logs.statusOf(amlo), DoseStatus.terlewat);
    });

    test('menunda sebelum jamnya tidak membuat dosis terlewat lebih awal', () async {
      final logs = await newService();
      final evening = doseAt(19, 'sch-siti-metformin');

      now = DateTime(2026, 5, 10, 15, 0);
      await logs.record(evening, DoseStatus.ditunda);
      now = DateTime(2026, 5, 10, 19, 30);
      expect(logs.statusOf(evening), DoseStatus.ditunda);
    });

    test('jawaban sudah minum tersimpan beserta waktunya', () async {
      final logs = await newService();
      now = DateTime(2026, 5, 10, 7, 5);
      await logs.record(doseAt(7, 'sch-siti-amlo'), DoseStatus.sudah);

      // Aplikasi dibuka ulang, catatan tetap ada.
      now = DateTime(2026, 5, 10, 21, 0);
      final reopened = await newService();
      final dose = reopened.dosesOn(DemoIds.siti, now).first;
      expect(dose.status, DoseStatus.sudah);
      expect(dose.note, 'Diminum 07.05');
    });

    test('event tidak dijawab dari D3 tidak menimpa jawaban pasien', () async {
      final logs = await newService();
      final amlo = doseAt(7, 'sch-siti-amlo');
      final metformin = doseAt(7, 'sch-siti-metformin');

      await logs.record(amlo, DoseStatus.sudah);
      await logs.markMissed(amlo.doseKey, DemoIds.siti);
      await logs.markMissed(metformin.doseKey, DemoIds.siti);
      expect(logs.statusOf(amlo), DoseStatus.sudah);
      expect(logs.statusOf(metformin), DoseStatus.terlewat);

      // Pasien masih boleh mencatat minum walau terlambat.
      await logs.record(metformin, DoseStatus.sudah);
      expect(logs.statusOf(metformin), DoseStatus.sudah);
    });

    test('kepatuhan hanya menghitung dosis yang sudah selesai', () async {
      final logs = await newService();
      await logs.record(doseAt(7, 'sch-siti-amlo'), DoseStatus.sudah);
      await logs.record(doseAt(7, 'sch-siti-metformin'), DoseStatus.dilewati);

      // Pukul 09.00 obat 19.00 belum waktunya, jadi tidak dihitung.
      now = DateTime(2026, 5, 10, 9, 0);
      var adherence = logs.adherenceOf(DemoIds.siti, days: 1);
      expect((adherence.taken, adherence.total), (1, 2));
      expect(adherence.label, '50%');
      expect(logs.dayResultOf(DemoIds.siti, now), DayResult.sebagian);

      // Pukul 20.30 obat 19.00 tidak dijawab sehingga terlewat.
      now = DateTime(2026, 5, 10, 20, 30);
      adherence = logs.adherenceOf(DemoIds.siti, days: 1);
      expect((adherence.taken, adherence.total), (1, 3));
    });

    test('riwayat hari: lengkap, terlewat, atau belum ada data', () async {
      final logs = await newService();
      expect(logs.dayResultOf(DemoIds.siti, now), DayResult.kosong);

      await logs.record(doseAt(7, 'sch-siti-amlo'), DoseStatus.sudah);
      await logs.record(doseAt(7, 'sch-siti-metformin'), DoseStatus.sudah);
      now = DateTime(2026, 5, 10, 9, 30);
      expect(logs.dayResultOf(DemoIds.siti, now), DayResult.lengkap);
      // Budi minum Glimepirid 08.00 dan tidak menjawab.
      expect(logs.dayResultOf(DemoIds.budi, now), DayResult.terlewat);
    });

    test('data demo berisi riwayat, tapi dosis yang belum tiba tidak diisi', () async {
      now = DateTime(2026, 5, 10, 9, 0);
      SharedPreferences.setMockInitialValues({});
      schedules = MedicationScheduleService(clock: () => now);
      await schedules.init();
      final logs = await newService();

      expect(logs.adherenceOf(DemoIds.siti).total, greaterThan(10));
      final evening = schedules.dosesOn(DemoIds.siti, now).last;
      expect(evening.time.hour, 19);
      expect(logs.logOf(evening.doseKey), isNull);
    });
  });

  group('Mode lansia (D8)', () {
    test('pilihan mode lansia tersimpan per pasien', () async {
      SharedPreferences.setMockInitialValues({});
      final mode = ElderlyModeService();
      await mode.init();
      await mode.setOn(DemoIds.siti, true);

      final reopened = ElderlyModeService();
      await reopened.init();
      expect(reopened.isOn(DemoIds.siti), isTrue);
      expect(reopened.isOn(DemoIds.budi), isFalse);
    });

    test('kalimat pengingat mudah didengar', () async {
      final logs = await newService();
      final dose = logs.dosesOn(DemoIds.siti, now).first;
      expect(
        doseSpeech('Siti', dose),
        'Siti, jam 7 waktunya minum Amlodipin 5 miligram, 1 tablet, sesudah makan.',
      );
      expect(spokenTime(DateTime(2026, 5, 10, 19, 30)), 'jam 19 lewat 30');
    });
  });
}
