import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/medicine_answer.dart';
import 'package:rawat_bareng/screens/family/family_home_page.dart';
import 'package:rawat_bareng/screens/medication/medicine_question_sheet.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/elderly_mode_service.dart';
import 'package:rawat_bareng/services/speech_service.dart';

/// Pengenal suara palsu: pasien "berbicara" lewat [say].
class FakeSpeech implements SpeechInput {
  FakeSpeech({this.available = true});

  final bool available;
  void Function(String text, bool isFinal)? _onText;
  void Function(String? error)? _onEnd;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    if (!available) return false;
    _onText = onText;
    _onEnd = onEnd;
    return true;
  }

  void say(String text) {
    _onText?.call(text, true);
    _onEnd?.call(null);
    _onText = null;
    _onEnd = null;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    _onText = null;
    _onEnd = null;
  }
}

/// Foto PNG 1×1 piksel.
final photo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// Hasil `ringkasan_obat` tanpa etiket.
final ringkasan = <String, dynamic>{
  'dikenal': true,
  'nama': 'Amlodipin 5 mg',
  'kegunaan': 'Membantu menurunkan tekanan darah.',
  'cara_minum': 'Bisa sebelum atau sesudah makan.',
  'efek_samping': ['pusing', 'kaki bengkak'],
  'perhatian': ['Bangun perlahan kalau pusing.'],
  'dari_etiket': <String>[],
};

void main() {
  group('Jawaban AI-5', () {
    test('asal jawaban: etiket, umum, atau apoteker', () {
      MedicineAnswer parse(Map<String, dynamic> json) => MedicineAnswer.fromAi(json);
      expect(parse({'jawaban': 'A', 'tercantum': true, 'sumber': 'etiket'}).source, AnswerSource.label);
      expect(parse({'jawaban': 'A', 'tercantum': false, 'sumber': 'umum'}).source, AnswerSource.general);
      expect(parse({'jawaban': 'A', 'tercantum': false, 'sumber': 'apoteker'}).source, AnswerSource.pharmacist);

      final empty = parse({'jawaban': ' ', 'tercantum': true});
      expect((empty.text, empty.source), (MedicineAnswer.unknown, AnswerSource.pharmacist));
    });

    test('AiService: nama obat atau foto cukup salah satu', () async {
      final inputs = <Map<String, dynamic>>[];
      final ai = AiService(
        call: (feature, input) async {
          expect(feature, 'penjelasan_obat');
          inputs.add(input);
          return {'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': false, 'sumber': 'umum'};
        },
      );

      await expectLater(ai.explainMedicine('  ', medicine: 'Amlodipin'), throwsA(isA<AiException>()));
      await expectLater(
        ai.explainMedicine('Obat ini untuk apa?', medicine: ' '),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('nama obat'))),
      );
      await expectLater(
        ai.explainMedicine('Obat ini untuk apa?', photo: Uint8List.fromList([1, 2, 3])),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('Format foto'))),
      );
      expect(inputs, isEmpty);

      await ai.explainMedicine('Untuk apa?', medicine: ' Amlodipin 5 mg ');
      expect(inputs.single, {'pertanyaan': 'Untuk apa?', 'obat': 'Amlodipin 5 mg'});

      await ai.explainMedicine(' Obat ini untuk apa? ${'a' * 400}', photo: photo);
      expect(inputs.last['pertanyaan'], hasLength(300));
      expect(inputs.last['tipe_gambar'], 'image/png');
      expect(base64Decode(inputs.last['gambar'] as String), photo);
      expect(inputs.last.containsKey('obat'), isFalse);
    });

    test('ringkasan umum disimpan; dengan foto atau tidak dikenal selalu baru', () async {
      final asked = <String?>[];
      final ai = AiService(
        call: (feature, input) async {
          expect(feature, 'ringkasan_obat');
          asked.add(input['obat'] as String?);
          return input['obat'] == 'Xyz' ? {'dikenal': false} : ringkasan;
        },
      );
      final first = await ai.summarizeMedicine(medicine: 'Amlodipin 5 mg');
      expect(first.known, isTrue);
      expect(first.speech, contains('informasi umum'));
      await ai.summarizeMedicine(medicine: 'amlodipin 5 mg');
      expect(asked, hasLength(1));

      await ai.summarizeMedicine(medicine: 'Amlodipin 5 mg', photo: photo);
      await ai.summarizeMedicine(photo: photo);
      expect((await ai.summarizeMedicine(medicine: 'Xyz')).known, isFalse);
      await ai.summarizeMedicine(medicine: 'Xyz');
      expect(asked, hasLength(5));
    });
  });

  group('Lembar Tanya soal obat', () {
    late FakeSpeech speech;
    late List<String> spoken;
    late List<Map<String, dynamic>> inputs;
    late Future<Map<String, dynamic>> Function() reply;

    setUp(() {
      speech = FakeSpeech();
      spoken = [];
      inputs = [];
      reply = () async => {'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true};
    });

    Future<void> openSheet(
      WidgetTester tester, {
      Future<Uint8List?> Function(ImageSource source)? pickPhoto,
      double textScale = 1,
      Size size = const Size(400, 900),
      String? medicineName = 'Amlodipin 5 mg',
      List<String> medicines = const [],
      bool autoRead = true,
    }) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final ai = AiService(
        call: (feature, input) {
          inputs.add(input);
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
                onPressed: () => showMedicineQuestionSheet(
                  context,
                  medicineName: medicineName,
                  medicines: medicines,
                  autoRead: autoRead,
                  ai: ai,
                  speech: speech,
                  pickPhoto: pickPhoto ?? (source) async => photo,
                  speak: (text) async => spoken.add(text),
                  stopSpeaking: () async {},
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

    /// Foto etiket, lalu buka kolom pertanyaan.
    Future<void> photoThenAsk(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('question-own')));
      await tester.pumpAndSettle();
    }

    testWidgets('tanpa etiket: pilih obat, lihat ringkasan umum, lalu bertanya', (tester) async {
      reply = () async => ringkasan;
      await openSheet(tester, medicineName: null, medicines: ['Amlodipin 5 mg', 'Metformin 500 mg']);

      await tester.tap(find.byKey(const Key('question-summary')));
      await tester.pump();
      expect(find.byKey(const Key('question-message')), findsOneWidget);
      expect(inputs, isEmpty);

      await tester.tap(find.text('Amlodipin 5 mg'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('question-summary')));
      await tester.pumpAndSettle();
      expect(inputs.single, {'obat': 'Amlodipin 5 mg'});
      expect(find.text('Membantu menurunkan tekanan darah.'), findsOneWidget);
      expect(find.text('• pusing\n• kaki bengkak'), findsOneWidget);
      expect(find.textContaining('lebih akurat kalau ada foto etiket'), findsOneWidget);
      expect(find.text('Dari etiket'), findsNothing);
      expect(spoken.single, contains('Membantu menurunkan tekanan darah.'));

      reply = () async => {'jawaban': 'Bisa kapan saja.', 'tercantum': false, 'sumber': 'umum'};
      await tester.ensureVisible(find.byKey(const Key('summary-ask')));
      await tester.tap(find.byKey(const Key('summary-ask')));
      await tester.pumpAndSettle();
      expect(find.text('Tanpa etiket: jawaban umum'), findsOneWidget);
      await tester.tap(find.text('Diminum sebelum atau sesudah makan?'));
      await tester.pumpAndSettle();
      expect(inputs.last, {'pertanyaan': 'Diminum sebelum atau sesudah makan?', 'obat': 'Amlodipin 5 mg'});
      expect(find.text('Bisa kapan saja.'), findsOneWidget);
      expect(find.textContaining('lebih akurat kalau ada foto etiket'), findsOneWidget);

      // Ajakan memotret membuka pilihan foto lagi.
      await tester.tap(find.byKey(const Key('question-add-label')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('question-camera')), findsOneWidget);
    });

    testWidgets('dengan etiket: tiap bagian diberi tanda asalnya', (tester) async {
      reply = () async => {
        ...ringkasan,
        'dari_etiket': ['cara_minum'],
      };
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('question-summary')));
      await tester.pumpAndSettle();
      expect(inputs.single.keys, containsAll(['obat', 'gambar']));
      expect(find.text('Dari etiket'), findsOneWidget);
      expect(find.text('Informasi umum'), findsNWidgets(3));
    });

    testWidgets('ganti obat membuang foto etiket obat sebelumnya', (tester) async {
      await openSheet(tester, medicines: ['Amlodipin 5 mg', 'Metformin 500 mg']);
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
      expect(find.text('Foto etiket siap'), findsOneWidget);
      await tester.tap(find.text('Metformin 500 mg'));
      await tester.pump();
      expect(find.text('Foto etiket siap'), findsNothing);
    });

    testWidgets('keluarga: tidak dibacakan otomatis; obat tidak dikenal diberi tahu', (tester) async {
      reply = () async => ringkasan;
      await openSheet(tester, autoRead: false);
      await tester.tap(find.byKey(const Key('question-summary')));
      await tester.pumpAndSettle();
      expect(spoken, isEmpty);
      await tester.ensureVisible(find.byKey(const Key('summary-read')));
      await tester.tap(find.byKey(const Key('summary-read')));
      await tester.pump();
      expect(spoken, hasLength(1));

      await tester.tap(find.byKey(const Key('question-add-label')));
      await tester.pumpAndSettle();
      reply = () async => {'dikenal': false};
      await tester.enterText(find.byKey(const Key('question-medicine')), 'Xyzabc');
      await tester.tap(find.byKey(const Key('question-summary')));
      await tester.pumpAndSettle();
      expect(find.textContaining('belum dikenali'), findsOneWidget);
    });

    testWidgets('kartu di beranda keluarga membuka lembar ini', (tester) async {
      // Membuka lembar tanya obat menghentikan suara dulu.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (call) async => 1,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MedicineSummaryCard(
              patient: AppUser(id: 'p1', name: 'Ibu Siti Aminah', email: 'siti@test.com', role: Role.pasien),
            ),
          ),
        ),
      );
      expect(find.text('Kegunaan dan efek samping obat Ibu Siti'), findsOneWidget);
      await tester.tap(find.byKey(const Key('family-medicine-summary')));
      await tester.pumpAndSettle();
      expect(tester.widget<MedicineQuestionSheet>(find.byType(MedicineQuestionSheet)).autoRead, isFalse);
    });

    testWidgets('foto, pilih contoh pertanyaan, jawaban dibacakan', (tester) async {
      await openSheet(tester);
      expect(find.text('Amlodipin 5 mg'), findsOneWidget);
      await photoThenAsk(tester);
      expect(find.text('Foto etiket siap'), findsOneWidget);

      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      await tester.tap(find.text('Obat ini untuk apa?'));
      await tester.pump();
      expect(find.text('AI sedang menyusun jawaban…'), findsOneWidget);

      answer.complete({'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true});
      await tester.pumpAndSettle();
      expect(find.text('Untuk menurunkan tekanan darah.'), findsOneWidget);
      expect(spoken, ['Untuk menurunkan tekanan darah.']);
      expect(inputs.single['pertanyaan'], 'Obat ini untuk apa?');
      expect(base64Decode(inputs.single['gambar'] as String), photo);

      await tester.tap(find.byKey(const Key('question-read-again')));
      await tester.pump();
      expect(spoken, hasLength(2));
    });

    testWidgets('AI tidak tahu: arahkan ke apoteker', (tester) async {
      reply = () async => {'jawaban': MedicineAnswer.unknown, 'tercantum': false, 'sumber': 'apoteker'};
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('question-gallery')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('question-own')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('question-field')), 'Boleh diminum dengan kopi?');
      await tester.tap(find.byKey(const Key('question-send')));
      await tester.pumpAndSettle();

      expect(find.text(MedicineAnswer.unknown), findsOneWidget);
      expect(find.text('Apoteker atau dokter bisa menjawab ini dengan pasti.'), findsOneWidget);

      // Tanya lagi memakai foto yang sama.
      await tester.tap(find.byKey(const Key('question-again')));
      await tester.pumpAndSettle();
      expect(find.text('Foto etiket siap'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('question-field'))).controller!.text, isEmpty);
    });

    testWidgets('bertanya dengan suara', (tester) async {
      await openSheet(tester);
      await photoThenAsk(tester);
      await tester.tap(find.byKey(const Key('question-mic')));
      await tester.pump();
      expect(find.text('Mendengarkan… silakan bertanya.'), findsOneWidget);

      speech.say('apa efek sampingnya');
      await tester.pump();
      expect(tester.widget<TextField>(find.byKey(const Key('question-field'))).controller!.text, 'apa efek sampingnya');
      await tester.tap(find.byKey(const Key('question-send')));
      await tester.pumpAndSettle();
      expect(inputs.single['pertanyaan'], 'apa efek sampingnya');
    });

    testWidgets('tanpa pengenal suara: diminta mengetik', (tester) async {
      speech = FakeSpeech(available: false);
      await openSheet(tester);
      await photoThenAsk(tester);
      await tester.tap(find.byKey(const Key('question-mic')));
      await tester.pumpAndSettle();
      expect(find.text('Pengenal suara tidak tersedia di HP ini. Ketik pertanyaannya.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('question-send')));
      await tester.pump();
      expect(find.text('Tulis atau ucapkan pertanyaannya dulu.'), findsOneWidget);
      expect(inputs, isEmpty);
    });

    testWidgets('AI gagal: pesan tampil dan pertanyaan tetap ada', (tester) async {
      reply = () async => throw const AiException('Kuota AI hari ini sudah habis. Silakan isi secara manual.');
      await openSheet(tester);
      await photoThenAsk(tester);
      await tester.tap(find.text('Apa efek sampingnya?'));
      await tester.pumpAndSettle();
      expect(find.text('Kuota AI hari ini sudah habis. Silakan isi secara manual.'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('question-field'))).controller!.text, 'Apa efek sampingnya?');
      expect(spoken, isEmpty);
    });

    testWidgets('Batal: jawaban yang datang terlambat diabaikan', (tester) async {
      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      await openSheet(tester);
      await photoThenAsk(tester);
      await tester.tap(find.text('Obat ini untuk apa?'));
      await tester.pump();
      await tester.tap(find.text('Batal'));
      await tester.pump();

      answer.complete({'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true});
      await tester.pumpAndSettle();
      expect(find.text('Untuk menurunkan tekanan darah.'), findsNothing);
      expect(find.text('Foto etiket siap'), findsOneWidget);
      expect(spoken, isEmpty);
    });

    testWidgets('kamera gagal dibuka: pesan tampil', (tester) async {
      await openSheet(tester, pickPhoto: (source) async => throw Exception('camera_access_denied'));
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('question-message')), findsOneWidget);
      expect(find.text('Foto etiket siap'), findsNothing);
    });

    testWidgets('mode lansia di HP kecil: tidak ada yang meluap', (tester) async {
      await openSheet(tester, textScale: ElderlyModeService.textScale, size: const Size(320, 640));
      // Isi lembar bisa digulir di layar kecil.
      Future<void> tap(Key key) async {
        await tester.ensureVisible(find.byKey(key));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(key));
        await tester.pumpAndSettle();
      }

      reply = () async => ringkasan;
      await tap(const Key('question-camera'));
      await tap(const Key('question-summary'));
      reply = () async => {'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true};
      await tap(const Key('summary-ask'));
      await tester.enterText(find.byKey(const Key('question-field')), 'Obat ini untuk apa?');
      await tap(const Key('question-send'));
      expect(find.text('Untuk menurunkan tekanan darah.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('question-again')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
