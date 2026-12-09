import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medication.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final today = DateTime(2026, 5, 10, 9, 0);

  MedicationScheduleService newService() =>
      MedicationScheduleService(clock: () => today);

  MedicationSchedule schedule({
    String id = 'sch-1',
    String patientId = 'p1',
    String medicineId = 'med-captopril',
    String medicineName = 'Captopril',
    String strength = '25 mg',
    int doseAmount = 1,
    List<MedicationTime> times = const [MedicationTime(7, 0)],
    DateTime? startDate,
    DateTime? endDate,
    String instruction = 'Sebelum makan',
    String note = '',
  }) => MedicationSchedule(
    id: id,
    patientId: patientId,
    medicineId: medicineId,
    medicineName: medicineName,
    strength: strength,
    doseAmount: doseAmount,
    times: times,
    startDate: startDate ?? DateTime(2026, 5, 1),
    endDate: endDate ?? DateTime(2026, 5, 31),
    instruction: instruction,
    note: note,
  );

  group('Jadwal obat (D2)', () {
    test('pertama kali dibuka berisi jadwal demo yang tersambung ke stok', () async {
      final service = newService();
      await service.init();

      expect(
        service.schedulesFor(DemoIds.siti).map((s) => s.medicineId),
        containsAll(['med-amlodipin', 'med-metformin']),
      );
      expect(service.schedulesFor(DemoIds.budi), hasLength(1));
    });

    test('jadwal baru tersimpan dan terbaca lagi setelah aplikasi dibuka ulang', () async {
      final service = newService();
      await service.init();
      final error = await service.save(
        schedule(
          medicineName: '  Captopril ',
          times: const [MedicationTime(19, 0), MedicationTime(7, 0)],
          note: 'Obat tensi',
        ),
      );
      expect(error, isNull);

      final reopened = newService();
      await reopened.init();
      final saved = reopened.schedulesFor('p1').single;

      expect(saved.medicineName, 'Captopril');
      expect(saved.strength, '25 mg');
      expect(saved.instruction, 'Sebelum makan');
      expect(saved.note, 'Obat tensi');
      expect(saved.timesLabel, '07.00 · 19.00');
      expect(saved.startDate, DateTime(2026, 5, 1));
      expect(saved.endDate, DateTime(2026, 5, 31));
    });

    test('mengubah jadwal mengganti data lama, bukan menambah', () async {
      final service = newService();
      await service.init();
      await service.save(schedule());
      await service.save(
        schedule(doseAmount: 2, times: const [MedicationTime(8, 30)]),
      );

      final saved = service.schedulesFor('p1').single;
      expect(saved.doseAmount, 2);
      expect(saved.timesLabel, '08.30');
    });

    test('jadwal bisa dihapus', () async {
      final service = newService();
      await service.init();
      await service.save(schedule());

      expect(await service.delete('sch-1'), isTrue);
      expect(service.schedulesFor('p1'), isEmpty);
      expect(await service.delete('tidak-ada'), isFalse);
    });

    test('isian yang salah ditolak dan tidak disimpan', () async {
      final service = newService();
      await service.init();

      expect(await service.save(schedule(medicineName: ' ')), 'Nama obat wajib diisi');
      expect(
        await service.save(schedule(doseAmount: 0)),
        'Jumlah obat sekali minum minimal 1',
      );
      expect(
        await service.save(schedule(times: const [])),
        'Tambahkan minimal satu jam minum',
      );
      expect(
        await service.save(
          schedule(times: const [MedicationTime(7, 0), MedicationTime(7, 0)]),
        ),
        contains('jam minum yang sama'),
      );
      expect(
        await service.save(
          schedule(
            startDate: DateTime(2026, 5, 10),
            endDate: DateTime(2026, 5, 9),
          ),
        ),
        'Tanggal selesai tidak boleh sebelum tanggal mulai',
      );
      expect(service.schedulesFor('p1'), isEmpty);
    });

    test('jadwal hari ini urut jam dan hanya obat yang masih berlaku', () async {
      final service = newService();
      await service.init();
      await service.save(
        schedule(
          id: 'a',
          medicineName: 'Metformin',
          times: const [MedicationTime(19, 0), MedicationTime(7, 0)],
        ),
      );
      await service.save(
        schedule(id: 'b', medicineName: 'Amlodipin', times: const [MedicationTime(13, 0)]),
      );
      await service.save(
        schedule(
          id: 'selesai',
          endDate: DateTime(2026, 5, 9),
          times: const [MedicationTime(9, 0)],
        ),
      );
      await service.save(
        schedule(
          id: 'belum-mulai',
          startDate: DateTime(2026, 5, 11),
          times: const [MedicationTime(10, 0)],
        ),
      );

      final doses = service.dosesOn('p1', today);

      expect(
        doses.map((d) => '${d.schedule.id} ${d.time.hour}'),
        ['a 7', 'b 13', 'a 19'],
      );
      // Kunci dosis sama dengan yang dipakai pengingat D3.
      expect(doses.first.doseKey, 'a|2026-05-10|07:00');
    });

    test('jadwal dikelompokkan: sedang diminum, akan dimulai, sudah selesai', () async {
      final service = newService();
      await service.init();
      await service.save(schedule(id: 'aktif'));
      await service.save(
        schedule(id: 'nanti', startDate: DateTime(2026, 6, 1), endDate: DateTime(2026, 6, 30)),
      );
      await service.save(
        schedule(id: 'lama', startDate: DateTime(2026, 4, 1), endDate: DateTime(2026, 4, 30)),
      );

      expect(service.activeOf('p1').map((s) => s.id), ['aktif']);
      expect(service.upcomingOf('p1').map((s) => s.id), ['nanti']);
      expect(service.finishedOf('p1').map((s) => s.id), ['lama']);
    });

    test('obat yang sama memakai ID obat yang sama agar tersambung ke stok', () async {
      final service = newService();
      await service.init();

      // Sama dengan jadwal demo Ibu Siti (huruf besar/kecil dan spasi diabaikan).
      expect(
        service.resolveMedicineId(patientId: DemoIds.siti, medicineName: 'amlodipin', strength: '5mg'),
        'med-amlodipin',
      );
      // Kekuatan berbeda = obat berbeda.
      expect(
        service.resolveMedicineId(patientId: DemoIds.siti, medicineName: 'Amlodipin', strength: '10 mg'),
        'med-amlodipin-10-mg',
      );
      // Stok lama tanpa jadwal tersambung kembali.
      expect(
        service.resolveMedicineId(
          patientId: DemoIds.siti,
          medicineName: 'Captopril',
          strength: '25 mg',
          knownMedicines: const [(id: 'med-lama', name: 'Captopril', strength: '25 mg')],
        ),
        'med-lama',
      );
      // Jadwal yang diubah tetap memakai ID lamanya.
      expect(
        service.resolveMedicineId(
          patientId: DemoIds.siti,
          medicineName: 'Amlodipine',
          strength: '5 mg',
          currentId: 'med-amlodipin',
        ),
        'med-amlodipin',
      );
      // ID yang sudah dipakai obat lain diberi nomor.
      expect(
        service.resolveMedicineId(
          patientId: DemoIds.siti,
          medicineName: 'Captopril',
          strength: '',
          knownMedicines: const [(id: 'med-captopril', name: 'Kaptopril', strength: '')],
        ),
        'med-captopril-2',
      );
    });

    test('jadwal dari adapter sementara D3/D5 dipindahkan, tidak hilang', () async {
      SharedPreferences.setMockInitialValues({
        MedicationScheduleService.legacyAdapterKey: jsonEncode([schedule().toJson()]),
      });
      final service = newService();
      await service.init();

      expect(service.allSchedules.map((s) => s.id), ['sch-1']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(MedicationScheduleService.legacyAdapterKey), isNull);
      expect(prefs.getString(MedicationScheduleService.storageKey), isNotNull);
    });

    test('data rusak tidak membuat aplikasi gagal dibuka', () async {
      SharedPreferences.setMockInitialValues({
        MedicationScheduleService.storageKey: 'bukan json',
      });
      final service = newService();
      await service.init();

      expect(service.allSchedules, isEmpty);
    });

    test('perubahan jadwal memberi tahu pendengar (pengingat dan stok)', () async {
      final service = newService();
      await service.init();
      var notified = 0;
      service.addListener(() => notified++);

      await service.save(schedule());
      await service.delete('sch-1');
      await service.save(schedule(medicineName: ''));

      expect(notified, 2);
    });
  });

  group('Model jadwal obat', () {
    test('aturan makan dibaca dari teks anjuran', () {
      expect(MealTiming.fromInstruction('Sebelum makan pagi'), MealTiming.sebelumMakan);
      expect(MealTiming.fromInstruction('Setelah makan'), MealTiming.sesudahMakan);
      expect(MealTiming.fromInstruction('Bersama makanan'), MealTiming.saatMakan);
      expect(MealTiming.fromInstruction(''), MealTiming.bebas);

      final free = testSchedule(
        startDate: DateTime(2026, 5, 1),
        endDate: DateTime(2026, 5, 1),
        instruction: MealTiming.bebas.instruction,
      );
      expect(free.instructionLabel, 'Kapan saja');
      expect(free.durationDays, 1);
    });

    test('data lama tanpa catatan tetap terbaca', () {
      final json = testSchedule(
        startDate: DateTime(2026, 5, 1),
        endDate: DateTime(2026, 5, 31),
      ).toJson()..remove('note');

      final restored = MedicationSchedule.fromJson(json);
      expect(restored.note, '');
      expect(restored.displayName, 'Amlodipin 5 mg');
      expect(restored.doseLabel, '1 tablet');
    });
  });
}
