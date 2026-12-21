import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/models/health_record.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/models/voice_answer.dart';
import 'package:rawat_bareng/screens/dose/voice_answer_sheet.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/elderly_mode_service.dart';
import 'package:rawat_bareng/services/health_record_service.dart';
import 'package:rawat_bareng/services/speech_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pengenal suara palsu: tes menentukan apa yang "terdengar".
class FakeSpeech implements SpeechInput {
  FakeSpeech({this.available = true});

  final bool available;
  int starts = 0;
  void Function(String text, bool isFinal)? _onText;
  void Function(String? error)? _onEnd;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    starts++;
    if (!available) return false;
    _onText = onText;
    _onEnd = onEnd;
    return true;
  }

  /// Pasien mengucapkan [text] lalu diam.
  void say(String text) {
    final onText = _onText;
    final onEnd = _onEnd;
    _onText = null;
    _onEnd = null;
    onText?.call(text.substring(0, (text.length / 2).ceil()), false);
    onText?.call(text, true);
    onEnd?.call(null);
  }

  /// Tidak ada suara yang terdengar.
  void silence([String? error]) {
    final onEnd = _onEnd;
    _onText = null;
    _onEnd = null;
    onEnd?.call(error);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    _onText = null;
    _onEnd = null;
  }
}

/// AI palsu yang mencatat setiap permintaan.
class FakeAi {
  final calls = <(String, Map<String, dynamic>)>[];
  Future<Map<String, dynamic>> Function()? reply;

  late final service = AiService(
    call: (feature, input) async {
      calls.add((feature, input));
      final reply = this.reply;
      if (reply == null) throw StateError('AI tidak boleh dipanggil');
      return reply();
    },
  );
}

final amlodipin = MedicationSchedule(
  id: 'sch-amlo',
  patientId: 'pasien-1',
  medicineId: 'med-amlodipin',
  medicineName: 'Amlodipin',
  strength: '5 mg',
  times: const [MedicationTime(7, 0)],
  startDate: DateTime(2020, 1, 1),
  endDate: DateTime(2035, 12, 31),
  instruction: 'Sesudah makan',
);

/// Dosis yang jamnya sudah tiba 5 menit lalu.
Dose dueDose() => Dose(
  ScheduledDose(schedule: amlodipin, time: DateTime.now().subtract(const Duration(minutes: 5))),
);

/// Dosis yang jamnya belum tiba.
Dose laterDose() => Dose(
  ScheduledDose(schedule: amlodipin, time: DateTime.now().add(const Duration(hours: 3))),
);

void main() {
  group('Kata kunci di HP (AI-2)', () {
    test('jawaban sederhana dipahami tanpa AI', () {
      expect(matchVoiceKeywords('Sudah')?.intent, VoiceIntent.sudah);
      expect(matchVoiceKeywords('udah minum kok, Bu')?.intent, VoiceIntent.sudah);
      expect(matchVoiceKeywords('Sudahhh!!')?.intent, VoiceIntent.sudah);
      expect(matchVoiceKeywords('sampun')?.intent, VoiceIntent.sudah);
      expect(matchVoiceKeywords('belum, nanti habis makan')?.intent, VoiceIntent.tunda);
      expect(matchVoiceKeywords('nanti 10 menit lagi')?.intent, VoiceIntent.tunda);
      expect(matchVoiceKeywords('sebentar ya')?.intent, VoiceIntent.tunda);
      expect(matchVoiceKeywords('lewati saja')?.intent, VoiceIntent.lewati);
      expect(matchVoiceKeywords('udah')?.fromAi, isFalse);
      expect(matchVoiceKeywords('  udah  ')?.transcript, 'udah');
    });

    test('kalimat yang bisa salah arti dikirim ke AI', () {
      // "habis" di sini berarti obatnya habis, bukan sudah diminum.
      expect(matchVoiceKeywords('obatnya sudah habis'), isNull);
      // Keluhan selalu lewat AI supaya isi keluhannya tercatat.
      expect(matchVoiceKeywords('pusing, jadi belum'), isNull);
      // Dua maksud sekaligus.
      expect(matchVoiceKeywords('ya sudah nanti'), isNull);
      expect(matchVoiceKeywords('sudah lewat'), isNull);
      // Tidak ada kata kunci, atau ada penyangkalan.
      expect(matchVoiceKeywords('iya'), isNull);
      expect(matchVoiceKeywords('tidak mau'), isNull);
      expect(matchVoiceKeywords('udah 2'), isNull);
      expect(matchVoiceKeywords(''), isNull);
      expect(matchVoiceKeywords('sudah sudah sudah sudah sudah sudah sudah sudah sudah'), isNull);
    });

    test('kalimat keluhan yang menyebut sudah minum', () {
      expect(mentionsTaken('Sudah, tapi agak mual'), isTrue);
      expect(mentionsTaken('pusing, jadi belum'), isFalse);
      expect(mentionsTaken('belum sudah'), isFalse);
      expect(mentionsTaken('agak mual'), isFalse);
    });

    test('hasil AI dibaca dengan aman', () {
      final keluhan = VoiceAnswer.fromAi({'maksud': 'keluhan', 'tunda_menit': 30, 'keluhan': ' pusing '}, 'pusing');
      expect(keluhan.intent, VoiceIntent.keluhan);
      expect(keluhan.complaint, 'pusing');
      expect(keluhan.fromAi, isTrue);

      final tanpaIsi = VoiceAnswer.fromAi({'maksud': 'keluhan', 'keluhan': null}, 'lemas sekali');
      expect(tanpaIsi.complaint, 'lemas sekali');

      expect(VoiceAnswer.fromAi({'maksud': 'tunda', 'tunda_menit': 60}, 'sejam lagi').intent, VoiceIntent.tunda);
      expect(VoiceAnswer.fromAi({'maksud': 'tunda'}, 'x').complaint, isNull);
      expect(VoiceAnswer.fromAi({'maksud': 'tidak_jelas'}, 'x').intent, VoiceIntent.tidakJelas);
      expect(VoiceAnswer.fromAi({'maksud': 'hapus semua'}, 'x').intent, VoiceIntent.tidakJelas);
    });

    test('AiService mengirim kalimat dan nama obat saja', () async {
      final ai = FakeAi()..reply = () async => {'maksud': 'tunda', 'tunda_menit': 30, 'keluhan': null};
      final answer = await ai.service.understandVoice('  belum ah, nanti aja abis sholat  ', medicine: 'Amlodipin 5 mg');

      expect(answer.intent, VoiceIntent.tunda);
      expect(answer.transcript, 'belum ah, nanti aja abis sholat');
      expect(ai.calls.single.$1, 'lapor_suara');
      expect(ai.calls.single.$2, {'teks': 'belum ah, nanti aja abis sholat', 'obat': 'Amlodipin 5 mg'});

      // Batas Edge Function 300 karakter.
      await ai.service.understandVoice('a' * 400);
      expect((ai.calls.last.$2['teks'] as String).length, 300);
      expect(ai.calls.last.$2.containsKey('obat'), isFalse);

      // Kalimat kosong tidak memakai kuota.
      await expectLater(ai.service.understandVoice('   '), throwsA(isA<AiException>()));
      expect(ai.calls, hasLength(2));
    });
  });

  group('Lembar jawab suara (AI-2)', () {
    late FakeSpeech speech;
    late FakeAi ai;
    late List<VoiceAction?> results;

    setUp(() {
      speech = FakeSpeech();
      ai = FakeAi();
      results = [];
    });

    Future<void> open(WidgetTester tester, Dose dose) async {
      tester.view.physicalSize = const Size(1200, 2700);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    final action = await showModalBottomSheet<VoiceAction>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => VoiceAnswerSheet(dose: dose, speech: speech, ai: ai.service),
                    );
                    results.add(action);
                  },
                  child: const Text('buka'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    testWidgets('jawaban "udah" dipahami di HP lalu dikonfirmasi', (tester) async {
      await open(tester, dueDose());
      expect(find.text('Mendengarkan…'), findsOneWidget);

      speech.say('udah');
      await tester.pumpAndSettle();

      expect(find.text('Sudah minum'), findsOneWidget);
      expect(find.text('“udah”'), findsOneWidget);
      expect(ai.calls, isEmpty);

      await tester.tap(find.byKey(const Key('voice-confirm')));
      await tester.pumpAndSettle();

      final action = results.single!;
      expect(action.status, DoseStatus.sudah);
      expect(action.confirmed, isTrue);
      expect(action.complaint, isNull);
    });

    testWidgets('"pusing, jadi belum" dikirim ke AI: keluhan dicatat dan dosis ditunda', (tester) async {
      final reply = Completer<Map<String, dynamic>>();
      ai.reply = () => reply.future;
      await open(tester, dueDose());

      speech.say('pusing jadi belum');
      await tester.pump();
      expect(find.text('Memahami jawaban…'), findsOneWidget);
      expect(ai.calls.single.$1, 'lapor_suara');
      expect(ai.calls.single.$2, {'teks': 'pusing jadi belum', 'obat': 'Amlodipin 5 mg'});

      reply.complete({'maksud': 'keluhan', 'tunda_menit': 30, 'keluhan': 'pusing'});
      await tester.pumpAndSettle();

      expect(find.text('Ada keluhan'), findsOneWidget);
      expect(find.text('pusing'), findsOneWidget);
      expect(find.textContaining('segera hubungi dokter'), findsOneWidget);

      // Dokumen konsep: dosis ditunda dan dicatat sebagai keluhan.
      expect(
        find.descendant(of: find.byKey(const Key('voice-confirm')), matching: find.text('Catat keluhan · tunda 30 menit')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('voice-confirm')));
      await tester.pumpAndSettle();

      final action = results.single!;
      expect(action.status, DoseStatus.ditunda);
      expect(action.complaint, 'pusing');
      expect(action.confirmed, isTrue);
    });

    testWidgets('keluhan setelah minum obat: pilihan utama "sudah minum"', (tester) async {
      ai.reply = () async => {'maksud': 'keluhan', 'tunda_menit': 30, 'keluhan': 'agak mual'};
      await open(tester, dueDose());

      speech.say('sudah tapi agak mual');
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byKey(const Key('voice-confirm')), matching: find.text('Catat keluhan · sudah minum')),
        findsOneWidget,
      );
      await tester.tap(find.text('Catat keluhannya saja'));
      await tester.pumpAndSettle();

      final action = results.single!;
      expect(action.status, isNull);
      expect(action.complaint, 'agak mual');
    });

    testWidgets('AI gagal: pesan tampil dan tombol biasa tetap bisa dipakai', (tester) async {
      ai.reply = () async => throw const AiException('Kuota AI hari ini sudah habis. Silakan isi secara manual.');
      await open(tester, dueDose());

      speech.say('kayaknya tadi pagi udah deh tapi lupa');
      await tester.pumpAndSettle();

      expect(find.textContaining('Kuota AI hari ini sudah habis'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Sudah'));
      await tester.pumpAndSettle();

      final action = results.single!;
      expect(action.status, DoseStatus.sudah);
      expect(action.confirmed, isFalse);
    });

    testWidgets('AI tidak yakin: pasien diminta mengulang', (tester) async {
      ai.reply = () async => {'maksud': 'tidak_jelas', 'tunda_menit': null, 'keluhan': null};
      await open(tester, dueDose());

      speech.say('hmm gimana ya');
      await tester.pumpAndSettle();
      expect(find.textContaining('belum jelas'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Ulangi'));
      await tester.pumpAndSettle();
      expect(speech.starts, 2);
      expect(find.text('Mendengarkan…'), findsOneWidget);
    });

    testWidgets('suara tidak terdengar: bisa mengulang atau mengetik', (tester) async {
      await open(tester, dueDose());

      speech.silence();
      await tester.pumpAndSettle();
      expect(find.textContaining('Suara belum terdengar'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Ketik'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice-typed-field')), findsOneWidget);
    });

    testWidgets('tanpa pengenal suara pasien mengetik; "nanti" sebelum jamnya tidak menunda', (tester) async {
      speech = FakeSpeech(available: false);
      final dose = laterDose();
      await open(tester, dose);

      expect(find.textContaining('Pengenal suara tidak tersedia'), findsOneWidget);
      // Sebelum jam minum, tombol Tunda tidak ada, sama seperti tombol biasa.
      expect(find.widgetWithText(OutlinedButton, 'Tunda'), findsNothing);

      await tester.enterText(find.byKey(const Key('voice-typed-field')), 'nanti habis makan');
      await tester.tap(find.byKey(const Key('voice-send-button')));
      await tester.pumpAndSettle();

      expect(find.text('Tunda'), findsOneWidget);
      expect(find.textContaining('Pengingat tetap berbunyi pukul ${dose.time}'), findsOneWidget);
      expect(ai.calls, isEmpty);

      await tester.tap(find.byKey(const Key('voice-confirm')));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('jawaban AI yang datang setelah lembar ditutup diabaikan', (tester) async {
      final reply = Completer<Map<String, dynamic>>();
      ai.reply = () => reply.future;
      await open(tester, dueDose());

      speech.say('waduh lupa nih gimana');
      await tester.pump();
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(results, [null]);

      reply.complete({'maksud': 'sudah', 'tunda_menit': null, 'keluhan': null});
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(results, [null]);
    });
  });

  testWidgets('mode lansia: huruf besar di HP kecil tidak meluap', (tester) async {
    // HP kecil 320 x 640 dengan huruf mode lansia (D8).
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final speech = FakeSpeech();
    final ai = FakeAi()..reply = () async => {'maksud': 'keluhan', 'tunda_menit': 30, 'keluhan': 'pusing dan agak mual sejak pagi'};

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(ElderlyModeService.textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showModalBottomSheet<VoiceAction>(
                context: context,
                isScrollControlled: true,
                builder: (_) => VoiceAnswerSheet(dose: dueDose(), speech: speech, ai: ai.service),
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    speech.say('pusing jadi belum minum obatnya');
    await tester.pumpAndSettle();

    expect(find.text('Ada keluhan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keluhan dari suara masuk ke catatan kesehatan (D7)', (tester) async {
    SharedPreferences.setMockInitialValues({HealthRecordService.storageKey: '[]'});
    final records = HealthRecordService();
    await records.init();
    final dose = dueDose();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => applyVoiceAction(
                context,
                dose,
                const VoiceAction(complaint: '  pusing sejak pagi  ', confirmed: true),
                records: records,
              ),
              child: const Text('simpan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('simpan'));
    await tester.pumpAndSettle();

    final saved = records.recordsOf('pasien-1', type: RecordType.keluhan);
    expect(saved.single.note, 'pusing sejak pagi');
    expect(find.text('Keluhan dicatat. Keluarga bisa melihatnya.'), findsOneWidget);
  });
}
