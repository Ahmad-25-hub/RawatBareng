import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/services/speech_service.dart';

/// Pengenal suara HP palsu yang bisa berhenti sendiri seperti Android.
class FakeDevice implements SpeechInput {
  int starts = 0;
  int cancels = 0;
  int stops = 0;

  /// Hasil start berikutnya; kosong berarti berhasil.
  final failingStarts = <bool>[];

  /// Diisi jika start menunggu, misalnya dialog izin mikrofon.
  Completer<void>? permission;

  /// True jika [stop] langsung menutup sesi, seperti HP pada umumnya.
  bool endsOnStop = true;

  void Function(String text, bool isFinal)? _onText;
  void Function(String? error)? _onEnd;

  bool get listening => _onEnd != null;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    starts++;
    if (failingStarts.isNotEmpty && failingStarts.removeAt(0)) return false;
    await permission?.future;
    _onText = onText;
    _onEnd = onEnd;
    return true;
  }

  void partial(String text) => _onText?.call(text, false);

  /// HP memutus sesi: karena diam ([text] kosong) atau galat.
  void end({String? text, String? error}) {
    final onText = _onText;
    final onEnd = _onEnd;
    _onText = null;
    _onEnd = null;
    if (text != null) onText?.call(text, true);
    onEnd?.call(text == null ? error : null);
  }

  @override
  Future<void> stop() async {
    stops++;
    if (endsOnStop) end();
  }

  @override
  Future<void> cancel() async {
    cancels++;
    _onText = null;
    _onEnd = null;
  }
}

void main() {
  late FakeDevice device;
  late ContinuousSpeechInput speech;
  late List<(String, bool)> texts;
  late List<String?> ends;

  setUp(() {
    device = FakeDevice();
    speech = ContinuousSpeechInput(device);
    texts = [];
    ends = [];
  });

  Future<bool> start() => speech.start(onText: (text, isFinal) => texts.add((text, isFinal)), onEnd: ends.add);

  // testWidgets dipakai supaya waktu bisa dimajukan dan timer yang tertinggal
  // (mikrofon lupa dimatikan) membuat tes gagal.
  const afterRestart = Duration(seconds: 1);

  testWidgets('HP berhenti sendiri: disambung lagi dan teksnya digabung', (tester) async {
    expect(await start(), isTrue);
    device.partial('hari ini udah');
    device.end(text: 'hari ini udah minum paramex');
    await tester.pump(afterRestart);
    expect(device.starts, 2);
    // Sesi lama dibatalkan dulu, karena Android menolak dua sesi sekaligus.
    expect(device.cancels, 1);

    device.partial('tensi saya');
    expect(texts.last, ('hari ini udah minum paramex tensi saya', false));
    device.end(text: 'tensi saya 132/80');
    await tester.pump(afterRestart);
    expect(texts.any((t) => t.$2), isFalse);
    expect(ends, isEmpty);

    await speech.stop();
    expect(texts.last, ('hari ini udah minum paramex tensi saya 132/80', true));
    expect(ends, [null]);
    expect(device.listening, isFalse);
  });

  testWidgets('diam lama dan sesi yang macet tidak mengakhiri rekaman', (tester) async {
    await start();
    device.partial('tensi saya');
    device.end(error: DeviceSpeechInput.notHeard);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 5));
      device.end(error: DeviceSpeechInput.notHeard);
    }
    await tester.pump(afterRestart);
    // Sesi ini tidak pernah memberi kabar.
    final before = device.starts;
    await tester.pump(ContinuousSpeechInput.stalledAfter + afterRestart);
    await tester.pump(afterRestart);
    expect(device.starts, greaterThan(before));
    expect(ends, isEmpty);

    device.partial('132/80');
    // Kata yang belum menjadi hasil akhir tetap ikut.
    await speech.stop();
    expect(texts.last, ('tensi saya 132/80', true));
  });

  testWidgets('menekan Selesai di antara dua sesi langsung mengirim teks', (tester) async {
    await start();
    device.end(text: 'agak pusing');
    await speech.stop();
    expect(texts.last, ('agak pusing', true));
    await tester.pump(afterRestart);
    expect(device.starts, 1);
    expect(ends, [null]);
  });

  testWidgets('HP tidak menjawab saat dihentikan: teks tetap dikirim', (tester) async {
    device.endsOnStop = false;
    await start();
    device.partial('gula darah 110');
    await speech.stop();
    await speech.stop();
    expect(device.stops, 1);
    expect(ends, isEmpty);
    await tester.pump(ContinuousSpeechInput.stopTimeout);
    expect(texts.last, ('gula darah 110', true));
    expect(device.listening, isFalse);
  });

  testWidgets('galat sementara diulang, galat terus-menerus dilaporkan', (tester) async {
    await start();
    device.end(error: 'sibuk');
    await tester.pump(afterRestart);
    device.failingStarts.add(true);
    device.end(error: 'sibuk');
    await tester.pump(const Duration(seconds: 2));
    // Dua galat lalu start gagal: sudah tiga kali berturut-turut.
    expect(ends, hasLength(1));
    expect(ends.single, contains('berhenti'));

    ends.clear();
    await start();
    for (var i = 0; i < 4; i++) {
      device.end(error: 'sibuk');
      await tester.pump(const Duration(seconds: 2));
      device.partial('kata $i');
      device.end(text: 'kata $i');
      await tester.pump(afterRestart);
    }
    expect(ends, isEmpty);
    await speech.stop();
    expect(texts.last.$1, 'kata 0 kata 1 kata 2 kata 3');
  });

  testWidgets('HP ditinggal: mikrofon mati setelah 2 menit tanpa kata baru', (tester) async {
    await start();
    device.partial('sudah minum obat');
    for (var i = 0; i < 125; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(texts.last, ('sudah minum obat', true));
    expect(ends, [null]);
    expect(device.listening, isFalse);
  });

  testWidgets('dialog izin mikrofon yang lama dijawab tidak dianggap macet', (tester) async {
    device.permission = Completer();
    final started = start();
    await tester.pump(const Duration(seconds: 40));
    expect(device.starts, 1);
    device.permission!.complete();
    expect(await started, isTrue);
    device.partial('sudah');
    await speech.stop();
    expect(texts.last, ('sudah', true));

    // Lembar ditutup sebelum izin dijawab: mikrofon tidak menyala sendiri.
    device.permission = Completer();
    final late = start();
    await speech.cancel();
    device.permission!.complete();
    await late;
    expect(device.listening, isFalse);
  });

  testWidgets('dibatalkan atau tidak tersedia: tidak ada yang berjalan lagi', (tester) async {
    await start();
    device.end(text: 'sudah');
    await speech.cancel();
    final count = texts.length;
    await tester.pump(const Duration(minutes: 3));
    expect(device.starts, 1);
    expect(texts, hasLength(count));
    expect(ends, isEmpty);

    device.failingStarts.add(true);
    expect(await start(), isFalse);
    await tester.pump(const Duration(minutes: 3));
    expect(ends, isEmpty);
  });
}
