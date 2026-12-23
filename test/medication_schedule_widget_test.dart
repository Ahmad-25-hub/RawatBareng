import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/screens/medication/medication_form_screen.dart';
import 'package:rawat_bareng/screens/medication/medication_schedule_page.dart';
import 'package:rawat_bareng/screens/medication/medicine_question_sheet.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:rawat_bareng/services/medicine_stock_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final today = DateTime(2026, 5, 10, 9, 0);
  final patient = AppUser(
    id: DemoIds.siti,
    name: 'Ibu Siti Aminah',
    email: 'siti@test.com',
    role: Role.pasien,
  );

  Future<(MedicationScheduleService, MedicineStockService)> services() async {
    final schedules = MedicationScheduleService(clock: () => today);
    await schedules.init();
    final stocks = MedicineStockService(
      scheduleSource: schedules,
      clock: () => today,
    );
    await stocks.init();
    return (schedules, stocks);
  }

  Widget page(
    MedicationScheduleService schedules,
    MedicineStockService stocks, {
    bool readOnly = false,
  }) => MaterialApp(
    home: MedicationSchedulePage(
      patient: patient,
      readOnly: readOnly,
      scheduleService: schedules,
      stockService: stocks,
      clock: () => today,
    ),
  );

  Finder inForm(Finder finder) =>
      find.descendant(of: find.byType(MedicationFormScreen), matching: finder);

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: inForm(find.byType(Scrollable)).first,
      );

  testWidgets('halaman jadwal obat menampilkan obat pasien', (tester) async {
    final (schedules, stocks) = await services();

    await tester.pumpWidget(page(schedules, stocks));
    await tester.pumpAndSettle();

    expect(find.text('Amlodipin 5 mg'), findsOneWidget);
    expect(find.text('Metformin 500 mg'), findsOneWidget);
    expect(find.text('1 tablet · Sesudah makan'), findsNWidgets(2));
    expect(find.text('3 kali minum obat'), findsOneWidget);
    expect(find.text('Tambah obat'), findsOneWidget);
    // Jadwal milik pasien lain tidak tampil.
    expect(find.textContaining('Glimepirid'), findsNothing);
  });

  testWidgets('keluarga: ketuk obat membuka ringkasan, bukan formulir', (tester) async {
    // Membuka lembar tanya obat menghentikan suara dulu.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => 1,
    );
    final (schedules, stocks) = await services();

    await tester.pumpWidget(page(schedules, stocks, readOnly: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jadwal obat Ibu Siti'), findsOneWidget);
    expect(find.text('Tambah obat'), findsNothing);
    await tester.tap(find.text('Amlodipin 5 mg'));
    await tester.pumpAndSettle();

    expect(find.byType(MedicationFormScreen), findsNothing);
    final sheet = tester.widget<MedicineQuestionSheet>(find.byType(MedicineQuestionSheet));
    expect((sheet.medicineName, sheet.autoRead), ('Amlodipin 5 mg', false));
  });

  testWidgets('formulir menolak jadwal tanpa nama obat', (tester) async {
    final (schedules, stocks) = await services();

    await tester.pumpWidget(page(schedules, stocks));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah obat'));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('save-schedule-button'));
    await scrollTo(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Nama obat wajib diisi'), findsOneWidget);
    expect(schedules.schedulesFor(DemoIds.siti), hasLength(2));
  });

  testWidgets('pasien bisa menambah obat beserta jumlah yang dimiliki', (
    tester,
  ) async {
    final (schedules, stocks) = await services();

    await tester.pumpWidget(page(schedules, stocks));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah obat'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('medicine-name-field')),
      'Captopril',
    );
    await tester.enterText(
      find.byKey(const Key('medicine-strength-field')),
      '25 mg',
    );
    // Kartu "Pindai etiket" (AI-1) ada di atas, jadi pilihan ini perlu digulir.
    await scrollTo(tester, find.text('2x sehari'));
    await tester.tap(find.text('2x sehari'));
    await tester.pump();

    final stockField = find.byKey(const Key('initial-stock-field'));
    await scrollTo(tester, stockField);
    await tester.enterText(stockField, '20');

    final save = find.byKey(const Key('save-schedule-button'));
    await scrollTo(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final saved = schedules
        .schedulesFor(DemoIds.siti)
        .firstWhere((s) => s.medicineName == 'Captopril');
    expect(saved.medicineId, 'med-captopril-25-mg');
    expect(saved.timesLabel, '07.00 · 19.00');
    expect(saved.instruction, 'Sesudah makan');

    final stock = stocks.stockOf(DemoIds.siti, 'med-captopril-25-mg');
    expect(stock?.quantity, 20);
    expect(stock?.unit, 'tablet');

    // Kembali ke daftar, obat baru langsung tampil.
    expect(find.byType(MedicationFormScreen), findsNothing);
    final newCard = find.text('Captopril 25 mg');
    await tester.scrollUntilVisible(
      newCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(newCard, findsOneWidget);
  });

  testWidgets('pasien bisa menghapus jadwal obat', (tester) async {
    final (schedules, stocks) = await services();

    await tester.pumpWidget(page(schedules, stocks));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amlodipin 5 mg'));
    await tester.pumpAndSettle();

    expect(find.text('Ubah Jadwal Obat'), findsOneWidget);
    await tester.tap(find.byTooltip('Hapus jadwal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();

    expect(schedules.schedulesFor(DemoIds.siti).map((s) => s.medicineName), [
      'Metformin',
    ]);
    expect(find.text('Amlodipin 5 mg'), findsNothing);
    // Stok tidak ikut terhapus.
    expect(stocks.stockOf(DemoIds.siti, 'med-amlodipin'), isNotNull);
  });
}
