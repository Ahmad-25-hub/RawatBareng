import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Mendengarkan jawaban pasien dan mengubahnya menjadi teks (fitur AI-2).
///
/// Memakai pengenal suara bawaan HP (Google di Android, Apple di iPhone,
/// Chrome di web), jadi suara tidak dikirim ke server RawatBareng.
/// Unit test boleh memakai implementasi palsu.
abstract class SpeechInput {
  /// Mulai mendengarkan.
  ///
  /// [onText] dipanggil setiap ada kata yang terdengar; `isFinal` bernilai
  /// true untuk hasil terakhir. [onEnd] dipanggil sekali saat berhenti
  /// mendengarkan, berisi pesan untuk pengguna jika gagal.
  ///
  /// Mengembalikan false jika mikrofon atau pengenal suara tidak tersedia
  /// (izin ditolak, HP tidak punya layanan pengenal suara, dan sebagainya).
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  });

  /// Berhenti dan memproses kata yang sudah terdengar.
  Future<void> stop();

  /// Berhenti tanpa memproses apa pun.
  Future<void> cancel();
}

/// [SpeechInput] dengan paket speech_to_text.
class DeviceSpeechInput implements SpeechInput {
  final _speech = SpeechToText();
  bool _ready = false;
  String? _localeId;

  void Function(String text, bool isFinal)? _onText;
  void Function(String? error)? _onEnd;
  String _lastText = '';

  /// Lama mendengarkan paling lama, dan lama diam sebelum dianggap selesai.
  /// Jawaban pendek tetap selesai karena diam; 45 detik cukup untuk lapor bebas.
  static const listenFor = Duration(seconds: 45);
  static const pauseFor = Duration(seconds: 4);

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    try {
      if (!_ready) {
        _ready = await _speech.initialize(onError: _handleError, onStatus: _handleStatus);
        if (!_ready) return false;
        _localeId = await _indonesianLocale();
      }
      _onText = onText;
      _onEnd = onEnd;
      _lastText = '';
      await _speech.listen(
        onResult: _handleResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenFor: listenFor,
          pauseFor: pauseFor,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          // Membantu pengenal suara menangkap jawaban yang paling sering.
          contextualPhrases: const [
            'sudah', 'udah', 'belum', 'nanti', 'habis makan', 'lewati', 'pusing', 'mual', //
            'minum obat', 'tensi', 'gula darah', 'puasa',
          ],
        ),
      );
      return true;
    } catch (error) {
      debugPrint('Pengenal suara tidak bisa dipakai: $error');
      _onText = null;
      _onEnd = null;
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    _onText = null;
    _onEnd = null;
    _lastText = '';
    try {
      await _speech.cancel();
    } catch (_) {}
  }

  /// Bahasa Indonesia jika tersedia di HP, selain itu bahasa bawaan HP.
  Future<String?> _indonesianLocale() async {
    try {
      final locales = await _speech.locales();
      for (final locale in locales) {
        final id = locale.localeId.toLowerCase().replaceAll('-', '_');
        if (id == 'id_id' || id == 'id' || id.startsWith('id_')) return locale.localeId;
      }
    } catch (_) {}
    return null;
  }

  void _handleResult(SpeechRecognitionResult result) {
    _lastText = result.recognizedWords;
    if (result.finalResult) {
      _finish(null);
    } else {
      _onText?.call(_lastText, false);
    }
  }

  void _handleStatus(String status) {
    if (status == SpeechToText.doneStatus) _finish(null);
  }

  void _handleError(SpeechRecognitionError error) {
    _finish(switch (error.errorMsg) {
      'error_no_match' || 'error_speech_timeout' => 'Suara belum terdengar jelas. Coba ulangi lebih dekat ke HP.',
      'error_permission' || 'error_insufficient_permissions' || 'not-allowed' =>
        'Izin mikrofon belum diberikan. Ketik jawabannya atau tekan tombol di bawah.',
      'error_network' || 'error_network_timeout' || 'network' =>
        'Pengenal suara butuh internet. Ketik jawabannya atau tekan tombol di bawah.',
      _ => 'Suara tidak bisa dikenali. Ketik jawabannya atau tekan tombol di bawah.',
    });
  }

  /// Kata yang sudah terdengar selalu diproses, walaupun pengenal suara
  /// berhenti karena galat atau mengirim status "selesai" lebih dulu.
  void _finish(String? error) {
    final onText = _onText;
    final onEnd = _onEnd;
    _onText = null;
    _onEnd = null;
    final text = _lastText.trim();
    _lastText = '';
    if (text.isNotEmpty) {
      onText?.call(text, true);
      onEnd?.call(null);
    } else {
      onEnd?.call(error);
    }
  }
}

/// Pengenal suara yang dipakai aplikasi.
final SpeechInput speechInput = DeviceSpeechInput();
