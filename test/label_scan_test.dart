import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/label_scan.dart';
import 'package:rawat_bareng/screens/medication/label_scan_flow.dart';
import 'package:rawat_bareng/screens/medication/medication_form_screen.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:rawat_bareng/services/medicine_stock_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contoh hasil Edge Function `ai` untuk fitur `pindai_etiket`.
Map<String, dynamic> obatContoh({
  String nama = 'CAPTOPRIL',
  Object? dosis = 1,
  List<String> perluDicek = const [],
}) => {
  'nama': nama,
  'kekuatan': '25 mg',
  'dosis_per_minum': dosis,
  'satuan': 'tab',
  'frekuensi_per_hari': 2,
  'waktu': ['pagi', 'malam'],
  'aturan_makan': 'sebelum',
  'jumlah': 20,
  'yakin': 0.9,
  'usulan_jam': ['07.00', '19.00'],
  'kolom_perlu_dicek': perluDicek,
};

final fotoJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

void main() {
  group('Hasil pindai etiket', () {
    test('dibaca dari JSON Edge Function', () {
      final hasil = LabelScanResult.fromJson({
        'obat': [
          obatContoh(perluDicek: ['kekuatan']),
          {'nama': '  '},
          {
            'nama': 'Metformin',
            'usulan_jam': ['25.00', 'pagi', '13:30'],
          },
        ],
        'perlu_dicek': ['jumlah tablet kurang jelas', ''],
        'catatan': 'Tanyakan ke apoteker.',
      });

      expect(hasil.medicines, hasLength(2));
      expect(hasil.notes, ['jumlah tablet kurang jelas']);
      expect(hasil.caution, 'Tanyakan ke apoteker.');

      final captopril = hasil.medicines.first;
      expect(captopril.formName, 'Captopril');
      expect(captopril.displayName, 'Captopril 25 mg');
      expect(captopril.formUnit, 'tablet');
      expect(captopril.wholeDose, 1);
      expect(captopril.mealTiming?.label, 'Sebelum makan');
      expect(captopril.suggestedTimes.map((t) => t.label), ['07.00', '19.00']);
      expect(captopril.fieldsToCheck, {ScanField.strength});
      // 20 tablet, 1 tablet 2x sehari = 10 hari.
      expect(captopril.coveredDays, 10);
      expect(captopril.summary, '1 tab · 2x sehari · sebelum makan');

      // Jam yang tidak masuk akal dibuang; nama huruf campuran dibiarkan.
      final metformin = hasil.medicines.last;
      expect(metformin.formName, 'Metformin');
      expect(metformin.suggestedTimes.map((t) => t.label), ['13.30']);
      expect(metformin.coveredDays, isNull);
      expect(metformin.summary, 'Aturan minum tidak terbaca');
    });

    test('dosis pecahan tidak dibulatkan', () {
      final obat = ScannedMedicine.fromJson(obatContoh(dosis: 0.5));
      expect(obat.wholeDose, isNull);
      expect(obat.doseText, '0,5');
      expect(obat.coveredDays, isNull);
    });

    test('satuan disamakan dengan pilihan formulir', () {
      String? satuan(String s) => ScannedMedicine(name: 'x', unit: s).formUnit;
      expect(satuan('Tablet'), 'tablet');
      expect(satuan('kaplet'), 'kaplet');
      expect(satuan('caps'), 'kapsul');
      expect(satuan('sdt'), 'sendok');
      expect(satuan('bungkus'), 'sachet');
      expect(satuan('puyer'), 'puyer');
    });
  });

  group('AiService', () {
    test('mengirim foto sebagai base64 ke fitur pindai_etiket', () async {
      String? fitur;
      Map<String, dynamic>? masukan;
      final ai = AiService(
        call: (feature, input) async {
          fitur = feature;
          masukan = input;
          return {
            'obat': [obatContoh()],
            'perlu_dicek': <String>[],
          };
        },
      );

      final hasil = await ai.scanLabel(fotoJpeg);

      expect(fitur, 'pindai_etiket');
      expect(masukan?['tipe_gambar'], 'image/jpeg');
      expect(base64Decode(masukan?['gambar'] as String), fotoJpeg);
      expect(hasil.medicines.single.formName, 'Captopril');
    });

    test(
      'foto bukan JPG/PNG/WebP atau terlalu besar ditolak tanpa memanggil AI',
      () async {
        var dipanggil = false;
        final ai = AiService(
          call: (_, _) async {
            dipanggil = true;
            return {};
          },
        );

        await expectLater(
          ai.scanLabel(Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74])),
          throwsA(isA<AiException>()),
        );
        final besar = Uint8List(AiService.maxPhotoBytes + 1)
          ..setAll(0, [0x89, 0x50, 0x4E, 0x47]);
        await expectLater(ai.scanLabel(besar), throwsA(isA<AiException>()));
        expect(dipanggil, isFalse);
        expect(
          AiService.imageTypeOf(
            Uint8List.fromList('RIFF\x00\x00\x00\x00WEBP'.codeUnits),
          ),
          'image/webp',
        );
      },
    );

    test('pesan galat memakai pesan dari Edge Function', () {
      final sibuk = AiService.errorFrom(503, {
        'ok': false,
        'galat': {
          'kode': 'AI_SIBUK',
          'pesan': 'AI sedang sibuk. Coba lagi sebentar lagi.',
        },
      });
      expect(sibuk.code, 'AI_SIBUK');
      expect(sibuk.message, 'AI sedang sibuk. Coba lagi sebentar lagi.');

      expect(AiService.errorFrom(429, 'teks').message, contains('Kuota'));
      expect(AiService.errorFrom(546, null).message, contains('sibuk'));
      expect(AiService.errorFrom(401, null).message, contains('login'));
    });
  });

  group('Formulir obat dengan pindai etiket', () {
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

    Future<void> openForm(
      WidgetTester tester,
      MedicationScheduleService schedules,
      MedicineStockService stocks,
      LabelScanner scanner,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicationFormScreen(
                    patient: patient,
                    scheduleService: schedules,
                    stockService: stocks,
                    labelScanner: scanner,
                  ),
                ),
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) =>
        tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find.byType(Scrollable).first,
        );

    String textOf(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

    testWidgets(
      'hasil pindai mengisi formulir, kolom kuning wajib dikonfirmasi',
      (tester) async {
        final (schedules, stocks) = await services();
        await openForm(
          tester,
          schedules,
          stocks,
          (_) async => ScanOutcome(
            medicine: ScannedMedicine.fromJson(
              obatContoh(perluDicek: ['kekuatan']),
            ),
            notes: const ['kekuatan obat agak buram'],
          ),
        );

        await tester.tap(find.byKey(const Key('scan-label-button')));
        await tester.pumpAndSettle();

        expect(find.text('Terisi dari etiket'), findsOneWidget);
        expect(find.text('Captopril 25 mg'), findsOneWidget);
        expect(find.text('• kekuatan obat agak buram'), findsOneWidget);
        expect(textOf(tester, 'medicine-name-field'), 'Captopril');
        expect(textOf(tester, 'medicine-strength-field'), '25 mg');
        expect(
          find.byKey(const ValueKey('needs-check-strength')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('needs-check-name')), findsNothing);
        expect(find.byKey(const ValueKey('needs-check-times')), findsNothing);

        // Mengubah kolom menghapus tanda kuningnya.
        await tester.enterText(
          find.byKey(const Key('medicine-strength-field')),
          '12,5 mg',
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('needs-check-strength')),
          findsNothing,
        );

        // Tanggal selesai dihitung dari jumlah obat, jadi tetap kuning.
        await scrollTo(tester, find.byKey(const ValueKey('needs-check-end')));
        expect(find.textContaining('cukup untuk 10 hari'), findsOneWidget);

        final save = find.byKey(const Key('save-schedule-button'));
        await scrollTo(tester, save);
        expect(textOf(tester, 'initial-stock-field'), '20');
        await tester.tap(save);
        await tester.pumpAndSettle();

        expect(find.text('Kolom kuning sudah benar?'), findsOneWidget);
        expect(find.textContaining('tanggal selesai'), findsOneWidget);
        await tester.tap(find.text('Sudah benar, simpan'));
        await tester.pumpAndSettle();

        final saved = schedules
            .schedulesFor(DemoIds.siti)
            .firstWhere((s) => s.medicineName == 'Captopril');
        expect(saved.strength, '12,5 mg');
        expect(saved.doseLabel, '1 tablet');
        expect(saved.timesLabel, '07.00 · 19.00');
        expect(saved.instruction, 'Sebelum makan');
        expect(saved.durationDays, 10);
        expect(stocks.stockOf(DemoIds.siti, saved.medicineId)?.quantity, 20);
      },
    );

    testWidgets('batal di dialog konfirmasi tidak menyimpan', (tester) async {
      final (schedules, stocks) = await services();
      await openForm(
        tester,
        schedules,
        stocks,
        (_) async => ScanOutcome(
          medicine: ScannedMedicine.fromJson(obatContoh(dosis: 0.5)),
        ),
      );
      await tester.tap(find.byKey(const Key('scan-label-button')));
      await tester.pumpAndSettle();

      // Setengah tablet tidak bisa diisi di formulir, jadi ditandai kuning
      // dan aturannya ditulis di catatan.
      expect(find.byKey(const ValueKey('needs-check-dose')), findsOneWidget);
      expect(find.textContaining('Etiket menulis 0,5 tablet'), findsOneWidget);

      final save = find.byKey(const Key('save-schedule-button'));
      await scrollTo(tester, save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(find.byType(MedicationFormScreen), findsOneWidget);
      expect(
        schedules
            .schedulesFor(DemoIds.siti)
            .where((s) => s.medicineName == 'Captopril'),
        isEmpty,
      );
    });

    testWidgets('formulir ubah jadwal tidak menampilkan tombol pindai', (
      tester,
    ) async {
      final (schedules, stocks) = await services();
      await tester.pumpWidget(
        MaterialApp(
          home: MedicationFormScreen(
            patient: patient,
            schedule: schedules.schedulesFor(DemoIds.siti).first,
            scheduleService: schedules,
            stockService: stocks,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('scan-label-button')), findsNothing);
    });
  });

  group('Alur pindai', () {
    Future<Future<ScanOutcome?> Function()> runFlow(
      WidgetTester tester,
      AiService ai,
    ) async {
      ScanOutcome? outcome;
      var done = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  outcome = await scanMedicineLabel(
                    context,
                    ai: ai,
                    pickPhoto: (_) async => fotoJpeg,
                  );
                  done = true;
                },
                child: const Text('pindai'),
              ),
            ),
          ),
        ),
      );
      return () async {
        expect(done, isTrue, reason: 'alur pindai belum selesai');
        return outcome;
      };
    }

    testWidgets('lebih dari satu obat: pengguna memilih satu', (tester) async {
      final result = await runFlow(
        tester,
        AiService(
          call: (_, _) async => {
            'obat': [obatContoh(), obatContoh(nama: 'Amlodipin')],
            'catatan':
                'Tanyakan ke apoteker apakah obat-obat ini aman diminum '
                'bersamaan.',
          },
        ),
      );
      await tester.tap(find.text('pindai'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tutupi nama pasien di etiket bila ada.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('scan-gallery-button')));
      await tester.pumpAndSettle();
      expect(find.text('2 obat terbaca'), findsOneWidget);
      expect(find.textContaining('Tanyakan ke apoteker'), findsOneWidget);

      await tester.tap(find.text('Amlodipin 25 mg'));
      await tester.pumpAndSettle();
      final outcome = await result();
      expect(outcome?.medicine.name, 'Amlodipin');
      expect(outcome?.caution, contains('apoteker'));
    });

    testWidgets('AI gagal: pesan tampil dan formulir manual tetap dipakai', (
      tester,
    ) async {
      final result = await runFlow(
        tester,
        AiService(
          call: (_, _) async => throw const AiException(
            'AI sedang sibuk. Coba lagi sebentar lagi.',
          ),
        ),
      );
      await tester.tap(find.text('pindai'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scan-camera-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('AI sedang sibuk. Coba lagi sebentar lagi.'),
        findsOneWidget,
      );
      expect(await result(), isNull);
    });

    testWidgets('etiket tidak terbaca: tawarkan foto ulang', (tester) async {
      var panggilan = 0;
      final result = await runFlow(
        tester,
        AiService(
          call: (_, _) async {
            panggilan++;
            return panggilan == 1
                ? {
                    'obat': <Object>[],
                    'perlu_dicek': ['Foto bukan etiket obat.'],
                  }
                : {
                    'obat': [obatContoh()],
                  };
          },
        ),
      );
      await tester.tap(find.text('pindai'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scan-camera-button')));
      await tester.pumpAndSettle();

      expect(find.text('Etiket belum terbaca'), findsOneWidget);
      expect(find.text('• Foto bukan etiket obat.'), findsOneWidget);
      await tester.tap(find.text('Foto ulang'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scan-camera-button')));
      await tester.pumpAndSettle();

      expect(panggilan, 2);
      expect((await result())?.medicine.formName, 'Captopril');
    });
  });
}
