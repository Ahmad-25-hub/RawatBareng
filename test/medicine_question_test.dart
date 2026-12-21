import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rawat_bareng/models/medicine_answer.dart';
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

void main() {
  group('Jawaban AI-5', () {
    test('hanya "tercantum" yang dianggap jawaban dari etiket', () {
      final listed = MedicineAnswer.fromAi({'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true});
      expect((listed.text, listed.listed), ('Untuk menurunkan tekanan darah.', true));

      final interaction = MedicineAnswer.fromAi({
        'jawaban': 'Tanyakan ke apoteker apakah obat-obat ini aman diminum bersamaan.',
        'tercantum': false,
      });
      expect((interaction.text, interaction.listed), ('Tanyakan ke apoteker apakah obat-obat ini aman diminum bersamaan.', false));

      final empty = MedicineAnswer.fromAi({'jawaban': ' ', 'tercantum': true});
      expect((empty.text, empty.listed), (MedicineAnswer.notListed, false));
    });

    test('AiService mengirim pertanyaan dan foto; tanpa foto tidak memanggil AI', () async {
      final inputs = <Map<String, dynamic>>[];
      final ai = AiService(
        call: (feature, input) async {
          expect(feature, 'penjelasan_obat');
          inputs.add(input);
          return {'jawaban': 'Untuk menurunkan tekanan darah.', 'tercantum': true};
        },
      );

      await expectLater(ai.explainMedicine('  ', photo: photo), throwsA(isA<AiException>()));
      await expectLater(
        ai.explainMedicine('Obat ini untuk apa?'),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('Foto etiket'))),
      );
      await expectLater(
        ai.explainMedicine('Obat ini untuk apa?', photo: Uint8List.fromList([1, 2, 3])),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('Format foto'))),
      );
      expect(inputs, isEmpty);

      final answer = await ai.explainMedicine(' Obat ini untuk apa? ${'a' * 400}', photo: photo);
      expect(answer.listed, isTrue);
      final input = inputs.single;
      expect(input['pertanyaan'], hasLength(300));
      expect(input['tipe_gambar'], 'image/png');
      expect(base64Decode(input['gambar'] as String), photo);
      expect(input.containsKey('teks_etiket'), isFalse);

      await ai.explainMedicine('Untuk apa?', labelText: 'Amlodipin 5 mg. Indikasi: hipertensi.');
      expect(inputs.last, {'pertanyaan': 'Untuk apa?', 'teks_etiket': 'Amlodipin 5 mg. Indikasi: hipertensi.'});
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
                  medicineName: 'Amlodipin 5 mg',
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

    testWidgets('foto, pilih contoh pertanyaan, jawaban dibacakan', (tester) async {
      await openSheet(tester);
      expect(find.text('Amlodipin 5 mg'), findsOneWidget);
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
      expect(find.text('Foto etiket siap'), findsOneWidget);

      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      await tester.tap(find.text('Obat ini untuk apa?'));
      await tester.pump();
      expect(find.text('AI sedang membaca etiket…'), findsOneWidget);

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

    testWidgets('tidak tertulis di etiket: arahkan ke apoteker', (tester) async {
      reply = () async => {'jawaban': MedicineAnswer.notListed, 'tercantum': false};
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('question-gallery')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('question-field')), 'Boleh diminum dengan kopi?');
      await tester.tap(find.byKey(const Key('question-send')));
      await tester.pumpAndSettle();

      expect(find.text(MedicineAnswer.notListed), findsOneWidget);
      expect(find.text('Untuk hal yang tidak tertulis di etiket, tanyakan ke apoteker atau dokter.'), findsOneWidget);

      // Tanya lagi memakai foto yang sama.
      await tester.tap(find.byKey(const Key('question-again')));
      await tester.pumpAndSettle();
      expect(find.text('Foto etiket siap'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('question-field'))).controller!.text, isEmpty);
    });

    testWidgets('bertanya dengan suara', (tester) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const Key('question-camera')));
      await tester.pumpAndSettle();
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

      await tap(const Key('question-camera'));
      await tester.enterText(find.byKey(const Key('question-field')), 'Obat ini untuk apa?');
      await tap(const Key('question-send'));
      expect(find.text('Untuk menurunkan tekanan darah.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('question-again')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
