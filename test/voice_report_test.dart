import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/models/health_record.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/models/voice_answer.dart';
import 'package:rawat_bareng/models/voice_report.dart';
import 'package:rawat_bareng/screens/dose/voice_answer_sheet.dart';
import 'package:rawat_bareng/screens/dose/voice_report_sheet.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/elderly_mode_service.dart';
import 'package:rawat_bareng/services/health_record_service.dart';
import 'package:rawat_bareng/services/speech_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kalimat = 'hari ini udah minum obat paramex, tensi saya tadi pagi cek di jam 08.00 itu 132/80';

/// Pengenal suara palsu: tes menentukan apa yang "terdengar".
class FakeSpeech implements SpeechInput {
  void Function(String text, bool isFinal)? _onText;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    _onText = onText;
    return true;
  }

  void say(String text) => _onText?.call(text, true);

  /// Kata yang sudah terdengar, tetapi pasien belum selesai bicara.
  void partial(String text) => _onText?.call(text, false);

  int stops = 0;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> cancel() async => _onText = null;
}

MedicationSchedule schedule(String id, String name, String strength, List<int> hours) => MedicationSchedule(
  id: id,
  patientId: 'pasien-1',
  medicineId: 'med-$id',
  medicineName: name,
  strength: strength,
  times: [for (final hour in hours) MedicationTime(hour, 0)],
  startDate: DateTime(2026, 12, 1),
  endDate: DateTime(2026, 12, 31),
);

final amlodipin = schedule('amlo', 'Amlodipin', '5 mg', [7]);
final metformin = schedule('metf', 'Metformin', '500 mg', [7, 19]);

/// Selasa 22 Desember 2026 pukul 14.30.
final now = DateTime(2026, 12, 22, 14, 30);

/// Dosis hari itu; [taken] berisi kunci dosis yang sudah tercatat diminum.
List<Dose> Function(DateTime) dosesWith({Set<String> taken = const {}}) => (day) {
  final doses = [
    for (final s in [amlodipin, metformin])
      for (final time in s.times)
        Dose(
          ScheduledDose(schedule: s, time: time.onDate(day)),
          status: taken.contains(s.doseKeyFor(time.onDate(day))) ? DoseStatus.sudah : DoseStatus.belum,
        ),
  ];
  return doses..sort((a, b) => a.scheduled.time.compareTo(b.scheduled.time));
};

Map<String, dynamic> obat(String? nama, {String? jadwal, String? jam, String? waktu, int hari = 0, num? jumlah}) => {
  'nama': nama,
  'nama_jadwal': jadwal,
  'jumlah': jumlah,
  'satuan': jumlah == null ? null : 'tablet',
  'hari_lalu': hari,
  'jam': jam,
  'jam_perkiraan': false,
  'waktu': waktu,
  'perlu_dicek': false,
};

/// Jawaban Edge Function untuk [kalimat].
Map<String, dynamic> hasilContoh() => {
  'obat': [obat('paramex')],
  'tensi': [
    {'atas': 132, 'bawah': 80, 'hari_lalu': 0, 'jam': '08.00', 'jam_perkiraan': false, 'waktu': 'pagi', 'perlu_dicek': false},
  ],
  'gula': <dynamic>[],
  'keluhan': null,
  'tidak_dicatat': <dynamic>[],
};

List<ReportItem> build(Map<String, dynamic> json, {Set<String> taken = const {}, DateTime? at}) => buildReportItems(
  VoiceReport.fromAi(json, 'x'),
  patientId: 'pasien-1',
  now: at ?? now,
  dosesOn: dosesWith(taken: taken),
);

void main() {
  group('Isi laporan (AI-2 lapor bebas)', () {
    test('kalimat contoh: Paramex jadi catatan, tensi memakai jam yang disebut', () {
      final items = build(hasilContoh());
      expect(items, hasLength(2));

      final paramex = items[0] as RecordItem;
      expect(paramex.record.type, RecordType.keluhan);
      expect(paramex.record.note, 'Minum obat di luar jadwal: Paramex');
      expect(paramex.offScheduleMedicine, 'Paramex');

      final tensi = items[1] as RecordItem;
      expect(tensi.record.type, RecordType.tensi);
      expect(tensi.record.valueText, '132/80');
      expect(tensi.record.time, DateTime(2026, 12, 22, 8));
      expect(tensi.checkHint, isNull);
      // Dua catatan yang dibuat bersamaan tidak boleh saling menimpa.
      expect(paramex.record.id, isNot(tensi.record.id));
    });

    test('obat di jadwal menandai dosis yang tepat', () {
      DoseItem dose(Map<String, dynamic> o, {Set<String> taken = const {}, DateTime? at}) =>
          build({'obat': [o]}, taken: taken, at: at).single as DoseItem;

      // Tanpa jam: dosis terakhir yang sudah tiba, bukan dosis malam.
      expect(dose(obat('metformin', jadwal: 'Metformin 500 mg')).dose.time, '07.00');
      expect(dose(obat('metformin', jadwal: 'Metformin 500 mg')).checkHint, isNull);
      // Jam yang disebut menentukan dosisnya.
      expect(
        dose(obat('metformin', jadwal: 'Metformin 500 mg', jam: '19.10'), at: DateTime(2026, 12, 22, 21)).dose.time,
        '19.00',
      );
      // Kemarin malam.
      final kemarin = dose(obat('metformin', jadwal: 'Metformin 500 mg', jam: '19.00', hari: 1)).dose;
      expect(kemarin.scheduled.time, DateTime(2026, 12, 21, 19));
      // AI tidak menyamakan namanya, tetapi ejaannya sama.
      expect(dose(obat('amlodipine')).dose.schedule, amlodipin);

      // Sudah tercatat: tidak pindah ke dosis malam.
      final tercatat = dose(obat('metformin', jadwal: 'Metformin 500 mg'), taken: {'metf|2026-12-22|07:00'});
      expect(tercatat.dose.time, '07.00');
      expect(tercatat.alreadyTaken, isTrue);
    });

    test('dosis yang meragukan ditandai', () {
      ReportItem single(Map<String, dynamic> o, {DateTime? at}) => build({'obat': [o]}, at: at).single;

      expect(
        single(obat('amlodipin', jadwal: 'Amlodipin 5 mg'), at: DateTime(2026, 12, 22, 6)).checkHint,
        contains('baru pukul 07.00'),
      );
      expect(
        single(obat('amlodipin', jadwal: 'Amlodipin 5 mg', jumlah: 2)).checkHint,
        allOf(contains('Anda menyebut 2 tablet'), contains('jadwalnya 1 tablet')),
      );
      expect(single(obat('amlodipin', jadwal: 'Amlodipin 5 mg', jumlah: 1)).checkHint, isNull);
      expect(single({...obat('x', jadwal: 'Amlodipin 5 mg'), 'perlu_dicek': true}).checkHint, contains('kurang jelas'));
    });

    test('"sudah minum obat" tanpa nama: semua obat di jam itu, perlu diperiksa', () {
      final items = build({'obat': [obat(null)]}).cast<DoseItem>();
      expect(items.map((i) => (i.dose.schedule.medicineName, i.dose.time)), [
        ('Amlodipin', '07.00'),
        ('Metformin', '07.00'),
      ]);
      expect(items.every((i) => i.checkHint!.contains('tidak disebut')), isTrue);
    });

    test('obat yang disebut dua kali hanya dicatat sekali', () {
      final sama = obat('amlodipin', jadwal: 'Amlodipin 5 mg');
      expect(build({'obat': [sama, sama]}), hasLength(1));
    });

    test('waktu: tanpa jam = sekarang, perkiraan dan jam yang belum tiba ditandai', () {
      RecordItem tensi(Map<String, dynamic> kapan) =>
          build({
                'tensi': [
                  {'atas': 120, 'bawah': 80, ...kapan},
                ],
              }).single
              as RecordItem;

      expect(tensi({}).record.time, now);
      expect(tensi({}).checkHint, isNull);
      final pagi = tensi({'jam': '07.00', 'jam_perkiraan': true, 'waktu': 'pagi'});
      expect(pagi.record.time, DateTime(2026, 12, 22, 7));
      expect(pagi.checkHint, contains('perkiraan'));
      final belumTiba = tensi({'jam': '20.00'});
      expect(belumTiba.record.time, now);
      expect(belumTiba.checkHint, contains('perkiraan'));
      expect(tensi({'jam': '08.00', 'hari_lalu': 1}).record.time, DateTime(2026, 12, 21, 8));
      expect(tensi({'perlu_dicek': true}).checkHint, contains('kurang jelas'));
    });

    test('gula darah dan keluhan tercatat; jawaban AI yang rusak diabaikan', () {
      final items = build({
        'obat': ['rusak', null, obat(null, jadwal: 'Tidak Ada 1 mg')],
        'tensi': [
          {'atas': 80, 'bawah': 132},
          {'atas': '132', 'bawah': 80},
        ],
        'gula': [
          {'nilai': 110, 'keterangan': 'puasa'},
          {'nilai': null},
          {'nilai': 9000},
        ],
        'keluhan': ' pusing sejak pagi ',
        'tidak_dicatat': ['belum minum metformin', 5],
      }).cast<RecordItem>();

      expect(items.map((i) => i.record.valueText), [
        'Minum obat di luar jadwal: Tidak Ada 1 mg',
        '110',
        'pusing sejak pagi',
      ]);
      expect(items[1].record.note, 'Gula darah puasa');
      expect(build({}), isEmpty);
    });

    test('AiService mengirim jam sekarang dan nama obat, tanpa nama ganda', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final ai = AiService(
        call: (feature, input) async {
          calls.add((feature, input));
          return hasilContoh();
        },
      );
      final report = await ai.understandReport(
        '  $kalimat ',
        scheduledMedicines: ['Amlodipin 5 mg', 'Metformin 500 mg', 'Metformin 500 mg'],
        now: now,
      );
      expect(report.transcript, kalimat);
      expect(calls.single.$1, 'lapor_bebas');
      expect(calls.single.$2, {
        'teks': kalimat,
        'sekarang': '14.30',
        'obat_jadwal': ['Amlodipin 5 mg', 'Metformin 500 mg'],
      });
      await expectLater(
        ai.understandReport(' ', scheduledMedicines: const [], now: now),
        throwsA(isA<AiException>()),
      );
      expect(calls, hasLength(1));
    });

    test('kalimat berisi angka tensi dikenali dari lembar jawab dosis', () {
      expect(mentionsMeasurement(kalimat), isTrue);
      expect(mentionsMeasurement('sudah, gula darah 110'), isTrue);
      expect(mentionsMeasurement('pusing, takut tensi naik'), isFalse);
      expect(mentionsMeasurement('nanti 10 menit lagi'), isFalse);
    });
  });

  group('Lembar lapor suara', () {
    late FakeSpeech speech;
    late List<Map<String, dynamic>> calls;
    late Future<Map<String, dynamic>> Function() reply;
    late List<VoiceReportResult?> results;

    setUp(() {
      speech = FakeSpeech();
      calls = [];
      results = [];
      reply = () async => hasilContoh();
    });

    Future<void> open(
      WidgetTester tester, {
      Set<String> taken = const {},
      String? initialText,
      Size size = const Size(400, 900),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final ai = AiService(
        call: (feature, input) {
          calls.add(input);
          return reply();
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => results.add(
                  await showModalBottomSheet<VoiceReportResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => VoiceReportSheet(
                      patientId: 'pasien-1',
                      speech: speech,
                      ai: ai,
                      dosesOn: dosesWith(taken: taken),
                      clock: () => now,
                      initialText: initialText,
                    ),
                  ),
                ),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    testWidgets('sekali bicara, sekali tekan Simpan', (tester) async {
      await open(tester);
      speech.say(kalimat);
      await tester.pumpAndSettle();

      expect(find.text('Tensi 132/80 mmHg'), findsOneWidget);
      expect(find.text('Minum obat di luar jadwal: Paramex'), findsOneWidget);
      expect(find.textContaining('Tanyakan ke apoteker'), findsOneWidget);
      // Belum ada yang dicatat sebelum pasien menekan Simpan.
      expect(results, isEmpty);

      await tester.tap(find.text('Simpan semua'));
      await tester.pumpAndSettle();
      expect(results.single!.items, hasLength(2));
      expect(results.single!.manual, isFalse);
    });

    testWidgets('selama belum menekan Selesai bicara, laporan belum dikirim', (tester) async {
      await open(tester, size: const Size(360, 640));
      speech.partial('tensi saya tadi pagi ${'dan seterusnya ' * 30}');
      await tester.pump();
      expect(find.textContaining('Masih mendengarkan'), findsOneWidget);
      expect(calls, isEmpty);

      // Teks panjang tidak mendorong tombol keluar layar.
      final stop = find.byKey(const Key('voice-report-stop'));
      expect(stop.hitTestable(), findsOneWidget);
      await tester.tap(stop);
      await tester.pump();
      expect(speech.stops, 1);
      expect(tester.widget<FilledButton>(stop).onPressed, isNull);

      speech.say(kalimat);
      await tester.pumpAndSettle();
      expect(find.text('Simpan semua'), findsOneWidget);
    });

    testWidgets('laporan lebih dari 500 huruf tidak dipotong diam-diam', (tester) async {
      final panjang = '${'hari ini saya jalan pagi ' * 22}tensi 132/80';
      await open(tester);
      speech.say(panjang);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.textContaining('terlalu panjang'), findsOneWidget);
      final field = find.byKey(const Key('voice-report-field'));
      String typed() => tester.widget<TextField>(field).controller!.text;
      expect(typed(), panjang);

      // Menghapus sebagian dari depan tidak ikut membuang angka di belakang.
      final sebagian = panjang.substring(5);
      expect(sebagian.length, greaterThan(500));
      await tester.enterText(field, sebagian);
      expect(typed(), sebagian);
    });

    testWidgets('baris yang tidak dicentang tidak ikut disimpan', (tester) async {
      await open(tester, initialText: kalimat);
      await tester.tap(find.text('Minum obat di luar jadwal: Paramex'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan 1 catatan'));
      await tester.pumpAndSettle();
      expect((results.single!.items.single as RecordItem).record.type, RecordType.tensi);
    });

    testWidgets('angka yang salah dengar bisa diperbaiki', (tester) async {
      reply = () async => {
        'tensi': [
          {'atas': 182, 'bawah': 80, 'perlu_dicek': true},
        ],
      };
      await open(tester, initialText: 'tensi seratus tiga dua per delapan puluh');
      expect(find.byKey(const ValueKey('needs-check-report-0')), findsOneWidget);

      await tester.tap(find.byTooltip('Ubah angka atau jam'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit-first')), '32');
      await tester.tap(find.byKey(const Key('edit-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('kurang tepat'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('edit-first')), '132');
      await tester.tap(find.byKey(const Key('edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('Tensi 132/80 mmHg'), findsOneWidget);
      expect(find.byKey(const ValueKey('needs-check-report-0')), findsNothing);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect((results.single!.items.single as RecordItem).record.systolic, 132);
    });

    testWidgets('dosis yang sudah tercatat tidak disimpan dua kali', (tester) async {
      reply = () async => {
        'obat': [obat('amlodipin', jadwal: 'Amlodipin 5 mg')],
        'tidak_dicatat': ['belum minum metformin'],
      };
      await open(tester, initialText: 'udah minum amlodipin, metformin belum', taken: {'amlo|2026-12-22|07:00'});
      expect(find.textContaining('sudah tercatat sebelumnya'), findsOneWidget);
      expect(find.text('Tidak dicatat: belum minum metformin.'), findsOneWidget);
      expect(find.byKey(const Key('voice-report-save')), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Tutup'));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('AI sibuk: kalimat dikirim lagi tanpa bicara ulang, atau isi manual', (tester) async {
      reply = () async => throw const AiException('AI sedang sibuk.');
      await open(tester, initialText: kalimat);
      expect(find.text('AI sedang sibuk.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice-report-resend')));
      await tester.pumpAndSettle();
      expect(calls.map((c) => c['teks']), [kalimat, kalimat]);

      await tester.tap(find.byKey(const Key('voice-report-manual')));
      await tester.pumpAndSettle();
      expect(results.single!.manual, isTrue);
    });

    testWidgets('tidak ada yang bisa dicatat: pasien diberi tahu, tidak ada tombol simpan', (tester) async {
      reply = () async => {
        'tidak_dicatat': ['Angka tensi 13/80 tidak wajar'],
      };
      await open(tester, initialText: 'tensi 13/80');
      expect(find.textContaining('Angka tensi 13/80 tidak wajar'), findsOneWidget);
      expect(find.byKey(const Key('voice-report-save')), findsNothing);
      expect(find.byKey(const Key('voice-report-resend')), findsNothing);
    });

    testWidgets('AI lambat: pesan berubah, dan jawaban setelah lembar ditutup diabaikan', (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      reply = () => pending.future;
      await open(tester, size: const Size(400, 900));
      speech.say(kalimat);
      await tester.pump();
      expect(find.text('Menyusun laporan…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 31));
      expect(find.textContaining('masih mencoba'), findsOneWidget);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      pending.complete(hasilContoh());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(results, [null]);
    });

    testWidgets('mode lansia: huruf besar di HP kecil tidak meluap', (tester) async {
      reply = () async => {
        ...hasilContoh(),
        'obat': [obat('paramex'), obat(null), obat('amlodipin', jadwal: 'Amlodipin 5 mg', jumlah: 2)],
        'keluhan': 'pusing dan agak mual sejak bangun tidur tadi pagi',
        'tidak_dicatat': ['belum minum vitamin'],
      };
      await open(tester, initialText: kalimat, size: const Size(320, 640), textScale: ElderlyModeService.textScale);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byTooltip('Ubah angka atau jam'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ubah angka atau jam'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('menyimpan: catatan masuk D7, dosis dicatat sekali, satu pesan', (tester) async {
    SharedPreferences.setMockInitialValues({HealthRecordService.storageKey: '[]'});
    final records = HealthRecordService();
    await records.init();
    final taken = <String>[];
    final items = build({
      ...hasilContoh(),
      'obat': [
        obat('paramex'),
        obat('amlodipin', jadwal: 'Amlodipin 5 mg'),
        obat('metformin', jadwal: 'Metformin 500 mg'),
      ],
    }, taken: {'metf|2026-12-22|07:00'});

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => applyVoiceReport(
                context,
                items,
                records: records,
                recordDose: (dose) async => taken.add(dose.doseKey),
              ),
              child: const Text('simpan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('simpan'));
    await tester.pumpAndSettle();

    expect(taken, ['amlo|2026-12-22|07:00']);
    expect(records.latestOf('pasien-1', RecordType.tensi)!.valueText, '132/80');
    expect(records.recordsOf('pasien-1', type: RecordType.keluhan).single.note, contains('Paramex'));
    expect(find.textContaining('3 catatan tersimpan'), findsOneWidget);
  });

  testWidgets('tombol jawab dosis meneruskan kalimat berisi tensi ke lapor bebas', (tester) async {
    final speech = FakeSpeech();
    VoiceAction? action;
    final ai = AiService(call: (_, _) async => throw StateError('AI tidak boleh dipanggil di lembar ini'));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => action = await showModalBottomSheet<VoiceAction>(
                context: context,
                isScrollControlled: true,
                builder: (_) => VoiceAnswerSheet(dose: dosesWith()(now).first, speech: speech, ai: ai),
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    speech.say(kalimat);
    await tester.pumpAndSettle();
    expect(action!.report, kalimat);
    expect(action!.status, isNull);
  });
}
