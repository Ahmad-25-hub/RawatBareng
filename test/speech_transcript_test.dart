import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/services/speech_transcript.dart';

void main() {
  /// Setiap teks datang berurutan; awalan "|" berarti sesudah jeda.
  String hear(List<String> results) {
    final transcript = SpeechTranscript();
    for (final result in results) {
      final paused = result.startsWith('|');
      transcript.add(paused ? result.substring(1) : result, afterPause: paused);
    }
    return transcript.text;
  }

  test('kalimat yang terus bertambah tidak digandakan', () {
    expect(hear(['|saya', 'saya sudah', '|saya sudah minum', 'saya sudah minum obat']), 'saya sudah minum obat');
  });

  test('perbaikan kata bukan kalimat baru', () {
    expect(hear(['|uda', '|sudah', 'sudah minum']), 'sudah minum');
    expect(hear(['|tensi saya seratus tiga puluh dua per delapan puluh', '|tensi saya 132/80']), 'tensi saya 132/80');
    expect(hear(['|seratus sepuluh', '|110']), '110');
    expect(hear(['|tensi 132', '|tensi 132/80']), 'tensi 132/80');
    expect(hear(['|hari ini uda minum obat', '|Hari ini sudah minum obat.']), 'Hari ini sudah minum obat.');
  });

  test('kalimat baru setelah jeda disambung', () {
    expect(hear(['|sudah minum obat', '|tensi', 'tensi saya 132/80']), 'sudah minum obat tensi saya 132/80');
    // Kata pertamanya sama dengan kalimat sebelumnya.
    expect(hear(['|saya sudah minum obat', '|saya', 'saya agak pusing']), 'saya sudah minum obat saya agak pusing');
    expect(hear(['|sudah', '|kaki pegal']), 'sudah kaki pegal');
    expect(hear(['|tensi 130/80', '|tensi', 'tensi 140/90']), 'tensi 130/80 tensi 140/90');
    expect(hear(['|satu', '|dua', 'dua tablet']), 'dua tablet');
  });

  test('kalimat baru dikenali walaupun jedanya tidak terdeteksi', () {
    expect(hear(['|saya sudah minum obat', 'tensi', 'tensi saya']), 'saya sudah minum obat tensi saya');
  });

  test('hasil yang mengulang semuanya tidak digandakan', () {
    const all = 'sudah minum obat tensi saya 132/80';
    expect(hear(['|sudah minum obat', '|tensi saya 132/80', all]), all);
    expect(hear(['|saya sudah minum obat', 'saya', 'saya sudah minum obat pagi']), 'saya sudah minum obat pagi');
  });

  test('tanda akhir kalimat dari HP', () {
    final transcript = SpeechTranscript()
      ..add('sudah minum obat', segmentEnd: true)
      ..add('sudah minum obat');
    expect(transcript.text, 'sudah minum obat');
    transcript
      ..add('', segmentEnd: true)
      ..add('kaki pegal', segmentEnd: true)
      ..add('  ');
    expect(transcript.text, 'sudah minum obat kaki pegal');
    transcript.clear();
    expect(transcript.text, '');
  });
}
