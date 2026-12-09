import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/dose_log.dart';

/// Membacakan pengingat dengan suara (fitur D8), memakai mesin suara bawaan
/// HP lewat flutter_tts. Tidak butuh internet atau server.
class VoiceService {
  final _tts = FlutterTts();

  Future<void> speak(String text) async {
    try {
      // Diatur setiap kali, karena di browser daftar suara baru tersedia
      // beberapa saat setelah halaman dibuka.
      await _tts.setLanguage('id-ID');
      // Di Android 0.5 = kecepatan normal, di web 1.0 = normal.
      // Dibuat sedikit lebih lambat supaya mudah ditangkap lansia.
      await _tts.setSpeechRate(kIsWeb ? 0.85 : 0.42);
      await _tts.stop();
      await _tts.speak(text);
    } catch (error) {
      // HP tanpa mesin suara tidak boleh membuat aplikasi crash.
      debugPrint('Gagal membacakan teks: $error');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}

final voice = VoiceService();

/// Jam yang enak didengar, contoh "jam 7" atau "jam 19 lewat 30".
String spokenTime(DateTime time) =>
    time.minute == 0 ? 'jam ${time.hour}' : 'jam ${time.hour} lewat ${time.minute}';

/// Kalimat pengingat untuk satu dosis, contoh:
/// "Siti, jam 7 waktunya minum Amlodipin 5 miligram, 1 tablet, sesudah makan."
String doseSpeech(String name, Dose dose) {
  final schedule = dose.schedule;
  final medicine = schedule.displayName.replaceAllMapped(RegExp(r'(\d)\s*mg\b'), (m) => '${m[1]} miligram');
  return '$name, ${spokenTime(dose.scheduled.time)} waktunya minum $medicine, '
      '${schedule.doseLabel}, ${schedule.instructionLabel.toLowerCase()}.';
}
