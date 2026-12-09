import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/models/medicine_stock.dart';
import 'package:rawat_bareng/services/medicine_stock_service.dart';
import 'package:rawat_bareng/utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medication.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final now = DateTime(2026, 5, 1, 6, 0);
  final start = DateTime(2026, 4, 1);
  final end = DateTime(2026, 12, 31);

  List<MedicationSchedule> defaultSchedules() => [
    testSchedule(
      id: 'sch-amlo',
      startDate: start,
      endDate: end,
      times: const [MedicationTime(7, 0)],
    ),
    testSchedule(
      id: 'sch-metformin',
      medicineId: 'med-metformin',
      medicineName: 'Metformin',
      strength: '500 mg',
      startDate: start,
      endDate: end,
      times: const [MedicationTime(7, 0), MedicationTime(19, 0)],
    ),
  ];

  group('Stok obat (D5)', () {
    test('data stok disimpan dan dibaca kembali', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 4);

      await service.addStock(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipin',
        strength: '5 mg',
        amount: 6,
      );

      final reopened = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await reopened.init();
      expect(reopened.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 10);
    });

    test('stok berkurang hanya setelah konsumsi dikonfirmasi', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();
      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 30,
      );

      final result = await service.consumeForTakenDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        doseRecordId: 'dose-1',
      );

      expect(result.status, StockConsumptionStatus.reduced);
      expect(result.reducedBy, 1);
      expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 29);
    });

    test(
      'dosis yang dilewati atau tidak valid tidak mengurangi stok',
      () async {
        final source = InMemoryMedicationScheduleSource(defaultSchedules());
        final service = MedicineStockService(
          scheduleSource: source,
          clock: () => now,
        );
        await service.init();

        // Tidak ada pemanggilan consumeForTakenDose untuk dosis yang dilewati.
        expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 4);

        final invalid = await service.consumeForTakenDose(
          patientId: DemoIds.siti,
          medicineId: 'med-amlodipin',
          doseRecordId: 'dose-x',
          amount: 0,
        );
        expect(invalid.status, StockConsumptionStatus.invalid);
        expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 4);
      },
    );

    test('stok tidak pernah menjadi negatif', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      final result = await service.consumeForTakenDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        doseRecordId: 'dose-besar',
        amount: 10,
      );

      expect(result.reducedBy, 4);
      expect(result.stock!.quantity, 0);
      expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 0);
    });

    test('satu ID dosis tidak mengurangi stok dua kali', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      final first = await service.consumeForTakenDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        doseRecordId: 'dose-sama',
      );
      final second = await service.consumeForTakenDose(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        doseRecordId: 'dose-sama',
      );

      expect(first.status, StockConsumptionStatus.reduced);
      expect(second.status, StockConsumptionStatus.duplicate);
      expect(second.reducedBy, 0);
      expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 3);
    });

    test('perkiraan tanggal habis mengikuti konsumsi harian jadwal', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();
      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 30,
      );
      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-metformin',
        quantity: 30,
      );

      expect(service.dailyDoseFor(DemoIds.siti, 'med-amlodipin'), 1);
      expect(service.daysRemainingFor(DemoIds.siti, 'med-amlodipin'), 30);
      expect(
        service.estimatedRunOutDate(DemoIds.siti, 'med-amlodipin'),
        dateOnly(now).add(const Duration(days: 30)),
      );

      // Metformin 2x sehari: 30 tablet / 2 = 15 hari.
      expect(service.dailyDoseFor(DemoIds.siti, 'med-metformin'), 2);
      expect(service.daysRemainingFor(DemoIds.siti, 'med-metformin'), 15);
      expect(
        service.estimatedRunOutDate(DemoIds.siti, 'med-metformin'),
        dateOnly(now).add(const Duration(days: 15)),
      );
    });

    test('dosis lebih dari satu tablet dihitung benar', () async {
      final source = InMemoryMedicationScheduleSource([
        testSchedule(
          doseAmount: 2,
          times: const [MedicationTime(7, 0), MedicationTime(19, 0)],
          startDate: start,
          endDate: end,
        ),
      ]);
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      // 2 tablet x 2 kali sehari = 4 tablet/hari.
      expect(service.dailyDoseFor(DemoIds.siti, 'med-amlodipin'), 4);
      expect(service.daysRemainingFor(DemoIds.siti, 'med-amlodipin'), 1);
    });

    test('tanpa jadwal aktif perkiraan habis tidak dihitung', () async {
      final source = InMemoryMedicationScheduleSource();
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();
      await service.addStock(
        patientId: DemoIds.siti,
        medicineId: 'med-baru',
        medicineName: 'Obat Baru',
        amount: 10,
      );

      expect(service.dailyDoseFor(DemoIds.siti, 'med-baru'), 0);
      expect(service.daysRemainingFor(DemoIds.siti, 'med-baru'), isNull);
      expect(service.estimatedRunOutDate(DemoIds.siti, 'med-baru'), isNull);
      expect(service.levelFor(DemoIds.siti, 'med-baru'), StockLevel.tidakDiketahui);
    });

    test('status stok mengikuti batas 7 hari', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 8,
      );
      expect(service.levelFor(DemoIds.siti, 'med-amlodipin'), StockLevel.aman);

      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 7,
      );
      expect(service.levelFor(DemoIds.siti, 'med-amlodipin'), StockLevel.menipis);

      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 0,
      );
      expect(service.levelFor(DemoIds.siti, 'med-amlodipin'), StockLevel.habis);
    });

    test('setiap pasien hanya melihat stok miliknya', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      final sitiStocks = service.stocksOf(DemoIds.siti);
      final budiStocks = service.stocksOf(DemoIds.budi);

      expect(sitiStocks.every((stock) => stock.patientId == DemoIds.siti), isTrue);
      expect(budiStocks.every((stock) => stock.patientId == DemoIds.budi), isTrue);
      expect(service.stockOf(DemoIds.siti, 'med-glimepirid'), isNull);
      expect(service.stockOf(DemoIds.budi, 'med-amlodipin'), isNull);
    });

    test('perubahan jadwal memperbarui perkiraan stok', () async {
      final source = InMemoryMedicationScheduleSource([
        testSchedule(startDate: start, endDate: end),
      ]);
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();
      await service.setQuantity(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        quantity: 30,
      );

      expect(service.daysRemainingFor(DemoIds.siti, 'med-amlodipin'), 30);

      source.replaceAll([
        testSchedule(doseAmount: 2, startDate: start, endDate: end),
      ]);

      expect(service.dailyDoseFor(DemoIds.siti, 'med-amlodipin'), 2);
      expect(service.daysRemainingFor(DemoIds.siti, 'med-amlodipin'), 15);
    });

    test('obat yang stoknya belum dicatat mengembalikan notFound', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();

      final result = await service.consumeForTakenDose(
        patientId: DemoIds.siti,
        medicineId: 'med-tidak-ada',
        doseRecordId: 'dose-hilang',
      );

      expect(result.status, StockConsumptionStatus.notFound);
      expect(result.reducedBy, 0);
    });

    test('nama obat di stok ikut jadwal yang diubah, jumlahnya tetap', () async {
      final source = InMemoryMedicationScheduleSource(defaultSchedules());
      final service = MedicineStockService(
        scheduleSource: source,
        clock: () => now,
      );
      await service.init();
      final before = service.stockOf(DemoIds.siti, 'med-amlodipin')!;

      final changed = await service.updateMedicineInfo(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipine',
        strength: '10 mg',
        unit: 'tablet',
      );
      final unchanged = await service.updateMedicineInfo(
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipine',
        strength: '10 mg',
        unit: 'tablet',
      );
      final missing = await service.updateMedicineInfo(
        patientId: DemoIds.siti,
        medicineId: 'med-tidak-ada',
        medicineName: 'X',
        strength: '',
        unit: 'tablet',
      );

      final after = service.stockOf(DemoIds.siti, 'med-amlodipin')!;
      expect(changed, isTrue);
      expect(unchanged, isFalse);
      expect(missing, isFalse);
      expect(after.medicineName, 'Amlodipine');
      expect(after.strength, '10 mg');
      expect(after.quantity, before.quantity);
    });
  });
}
