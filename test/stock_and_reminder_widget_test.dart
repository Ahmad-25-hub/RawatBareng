import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/screens/reminder/reminder_page.dart';
import 'package:rawat_bareng/screens/stock/medicine_stock_page.dart';
import 'package:rawat_bareng/services/medication_reminder_service.dart';
import 'package:rawat_bareng/services/medicine_stock_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_medication.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final now = DateTime(2026, 5, 1, 6, 0);
  final patient = AppUser(
    id: DemoIds.siti,
    name: 'Ibu Siti Aminah',
    email: 'siti@test.com',
    role: Role.pasien,
  );

  testWidgets('halaman stok pasien menampilkan sisa dan tombol tambah', (
    tester,
  ) async {
    final source = InMemoryMedicationScheduleSource([
      testSchedule(
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    ]);
    final service = MedicineStockService(
      scheduleSource: source,
      clock: () => now,
    );
    await service.init();

    await tester.pumpWidget(
      MaterialApp(
        home: MedicineStockPage(patient: patient, stockService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Amlodipin 5 mg'), findsOneWidget);
    expect(find.text('Sisa 4 tablet'), findsOneWidget);
    expect(find.text('Stok menipis'), findsOneWidget);
    expect(find.text('Tambah stok'), findsOneWidget);
  });

  testWidgets('tampilan keluarga tidak memiliki tombol tambah stok', (
    tester,
  ) async {
    final source = InMemoryMedicationScheduleSource([
      testSchedule(
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    ]);
    final service = MedicineStockService(
      scheduleSource: source,
      clock: () => now,
    );
    await service.init();

    await tester.pumpWidget(
      MaterialApp(
        home: MedicineStockPage(
          patient: patient,
          stockService: service,
          readOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Amlodipin 5 mg'), findsOneWidget);
    expect(find.text('Tambah stok'), findsNothing);
  });

  testWidgets('pasien dapat menambah stok dari halaman stok', (tester) async {
    final source = InMemoryMedicationScheduleSource([
      testSchedule(
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    ]);
    final service = MedicineStockService(
      scheduleSource: source,
      clock: () => now,
    );
    await service.init();

    await tester.pumpWidget(
      MaterialApp(
        home: MedicineStockPage(patient: patient, stockService: service),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah stok'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah stok obat'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '6');
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah stok'));
    await tester.pumpAndSettle();

    expect(service.stockOf(DemoIds.siti, 'med-amlodipin')!.quantity, 10);
  });

  testWidgets('halaman pengingat menampilkan jadwal dan status izin', (
    tester,
  ) async {
    final source = InMemoryMedicationScheduleSource([
      testSchedule(
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    ]);
    final gateway = FakeNotificationGateway();
    final service = MedicationReminderService(
      scheduleSource: source,
      gateway: gateway,
      clock: () => now,
      horizonDays: 1,
    );
    await service.init();

    await tester.pumpWidget(
      MaterialApp(
        home: ReminderPage(patient: patient, reminderService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Izin notifikasi belum diminta'), findsOneWidget);
    expect(find.text('Pengingat terjadwal'), findsOneWidget);
    expect(find.text('Amlodipin 5 mg'), findsOneWidget);
    expect(find.text('07.00'), findsOneWidget);
  });

  testWidgets('halaman pengingat menjelaskan keterbatasan web', (tester) async {
    final source = InMemoryMedicationScheduleSource([
      testSchedule(
        startDate: DateTime(2026, 4, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    ]);
    final gateway = FakeNotificationGateway(supported: false);
    final service = MedicationReminderService(
      scheduleSource: source,
      gateway: gateway,
      clock: () => now,
      horizonDays: 1,
    );
    await service.init();

    await tester.pumpWidget(
      MaterialApp(
        home: ReminderPage(patient: patient, reminderService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum didukung di perangkat ini'), findsOneWidget);
    expect(find.text('Izinkan notifikasi'), findsNothing);
  });
}
