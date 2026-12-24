import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/services/speech_service.dart';

/// Meniru sisi Android dari paket speech_to_text (SpeechToTextPlugin.kt):
/// menolak sesi baru selama sesi lama belum ditutup, dan mengirim status
/// "selesai" sebelum galatnya.
class FakeAndroid {
  static const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');

  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  bool listening = false;
  bool resultSent = false;
  int sessions = 0;
  int refused = 0;

  /// Galat yang langsung muncul di setiap sesi baru, misalnya internet mati.
  String? alwaysFails;

  void install() => messenger.setMockMethodCallHandler(channel, _handle);

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'initialize':
        return true;
      case 'locales':
        return ['en_US:English', 'id_ID:Indonesia'];
      case 'listen':
        if (listening) {
          refused++;
          return false;
        }
        sessions++;
        resultSent = false;
        listening = true;
        await _send('notifyStatus', 'listening');
        final error = alwaysFails;
        if (error != null) Future<void>.delayed(const Duration(milliseconds: 50), () => fail(error));
        return true;
      case 'stop' || 'cancel':
        if (!listening) return false;
        await _close();
        return true;
    }
    return null;
  }

  Future<void> _send(String method, Object? arguments) => messenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(MethodCall(method, arguments)),
    (_) {},
  );

  Future<void> _close() async {
    if (!listening) return;
    listening = false;
    await _send('notifyStatus', 'notListening');
    await _send('notifyStatus', resultSent ? 'done' : 'doneNoResult');
  }

  Future<void> hear(String words, {bool isFinal = false}) async {
    resultSent = true;
    await _send(
      'textRecognition',
      jsonEncode({
        'alternates': [
          {'recognizedWords': words, 'confidence': 0.9},
        ],
        'resultType': isFinal ? 2 : 0,
      }),
    );
  }

  Future<void> fail(String error) async {
    await _close();
    await _send('notifyError', jsonEncode({'errorMsg': error, 'permanent': true}));
  }
}

void main() {
  late FakeAndroid android;
  late List<(String, bool)> texts;
  late List<String?> ends;

  Future<bool> start(SpeechInput speech) =>
      speech.start(onText: (text, isFinal) => texts.add((text, isFinal)), onEnd: ends.add);

  setUp(() {
    android = FakeAndroid()..install();
    texts = [];
    ends = [];
  });

  testWidgets('laporan panjang tersambung walaupun Android memutus sesi', (tester) async {
    expect(await start(longSpeechInput), isTrue);
    await android.hear('hari ini udah');
    // Hasil akhir keluar, tetapi Android belum menutup sesinya.
    await android.hear('hari ini udah minum paramex', isFinal: true);
    await tester.pump(const Duration(seconds: 1));
    expect(android.sessions, 2);
    expect(android.refused, 0);

    // Pasien diam: Android menyerah, lalu didengarkan lagi.
    await android.fail('error_speech_timeout');
    await tester.pump(const Duration(seconds: 1));
    await android.fail('error_no_match');
    await tester.pump(const Duration(seconds: 1));
    expect(android.sessions, 4);

    await android.hear('tensi saya 132/80');
    await tester.pump(const Duration(seconds: 5));
    expect(ends, isEmpty);
    expect(texts.any((text) => text.$2), isFalse);

    await longSpeechInput.stop();
    await android.hear('tensi saya 132/80 jam 8', isFinal: true);
    await tester.pump(const Duration(seconds: 1));
    expect(texts.last, ('hari ini udah minum paramex tensi saya 132/80 jam 8', true));
    expect(ends, [null]);
    await tester.pump(const Duration(seconds: 5));
    expect(android.listening, isFalse);
    expect(android.sessions, 4);
  });

  testWidgets('diam lebih dari 10 detik tidak mengakhiri laporan', (tester) async {
    await start(longSpeechInput);
    await android.hear('tensi saya');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(ends, isEmpty);
    expect(android.listening, isTrue);
    await android.hear('132/80');
    await longSpeechInput.stop();
    await tester.pump(const Duration(seconds: 3));
    expect(texts.last, ('tensi saya 132/80', true));
  });

  testWidgets('internet mati: berhenti dan penyebabnya disampaikan', (tester) async {
    android.alwaysFails = 'error_network';
    await start(longSpeechInput);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(android.sessions, ContinuousSpeechInput.maxFailures);
    expect(ends.single, contains('internet'));
  });

  testWidgets('jawaban pendek tetap selesai sendiri setelah diam', (tester) async {
    await start(speechInput);
    await android.hear('sudah');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(texts.last, ('sudah', true));
    expect(ends, [null]);
    expect(android.sessions, 1);
    expect(android.listening, isFalse);
  });

  testWidgets('teks yang mulai dari kosong setelah jeda tidak menghapus kata lama', (tester) async {
    await start(longSpeechInput);
    await android.hear('saya sudah minum');
    await tester.pump(const Duration(milliseconds: 200));
    await android.hear('saya sudah minum amlodipin');
    await tester.pump(const Duration(seconds: 1));
    // Sesi yang sama, tetapi Android hanya mengirim kalimat baru.
    await android.hear('tensi');
    expect(texts.last, ('saya sudah minum amlodipin tensi', false));
    await tester.pump(const Duration(milliseconds: 200));
    await android.hear('tensi saya seratus tiga puluh');
    await tester.pump(const Duration(milliseconds: 200));
    await android.hear('tensi saya 132/80');
    await tester.pump(const Duration(seconds: 1));
    await android.hear('kaki agak pegal');
    await longSpeechInput.stop();
    await tester.pump(const Duration(seconds: 3));
    expect(android.sessions, 1);
    expect(texts.last, ('saya sudah minum amlodipin tensi saya 132/80 kaki agak pegal', true));
  });

  testWidgets('jawaban pendek juga tidak kehilangan kata sebelum jeda', (tester) async {
    await start(speechInput);
    await android.hear('sudah');
    await tester.pump(const Duration(seconds: 1));
    await android.hear('agak mual');
    await android.hear('agak mual', isFinal: true);
    await tester.pump(const Duration(seconds: 5));
    // Batas tunggu hasil akhir milik paket speech_to_text.
    await tester.pump(const Duration(seconds: 3));
    expect(texts.last, ('sudah agak mual', true));
    expect(ends, [null]);
  });
}
