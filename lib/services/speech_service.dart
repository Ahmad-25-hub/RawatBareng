import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'speech_transcript.dart';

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
  final _transcript = SpeechTranscript();

  /// Tidak ada kata baru selama ini berarti pasien sedang diam, jadi hasil
  /// berikutnya bisa berupa kalimat baru.
  static const pauseAfter = Duration(milliseconds: 700);
  Timer? _pauseTimer;

  /// Lama mendengarkan paling lama, dan lama diam sebelum jawaban pendek
  /// dianggap selesai. Laporan panjang memakai [ContinuousSpeechInput].
  static const shortListen = Duration(seconds: 45);
  static const shortPause = Duration(seconds: 4);

  /// Android mengirim status "selesai" sesaat sebelum galatnya, jadi galat
  /// ditunggu sebentar supaya penyebabnya tidak hilang.
  static const errorGrace = Duration(milliseconds: 300);
  Timer? _doneTimer;

  /// Pesan saat pengenal suara berhenti hanya karena tidak ada yang bicara.
  static const notHeard = 'Suara belum terdengar jelas. Coba ulangi lebih dekat ke HP.';

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
    Duration? listenFor = shortListen,
    Duration pauseFor = shortPause,
  }) async {
    try {
      if (!_ready) {
        _ready = await _speech.initialize(onError: _handleError, onStatus: _handleStatus);
        if (!_ready) return false;
        _localeId = await _indonesianLocale();
      }
      _doneTimer?.cancel();
      _pauseTimer?.cancel();
      _onText = onText;
      _onEnd = onEnd;
      _transcript.clear();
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
    _doneTimer?.cancel();
    _pauseTimer?.cancel();
    _onText = null;
    _onEnd = null;
    _transcript.clear();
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
    // Hasil yang terlambat setelah selesai tidak ikut ke rekaman berikutnya.
    if (_onEnd == null) return;
    _transcript.add(
      result.recognizedWords,
      afterPause: !(_pauseTimer?.isActive ?? false),
      segmentEnd: result.resultTypeValue == ResultType.intermediate,
    );
    _pauseTimer?.cancel();
    if (result.finalResult) {
      _finish(null);
    } else {
      _pauseTimer = Timer(pauseAfter, () {});
      _onText?.call(_transcript.text, false);
    }
  }

  void _handleStatus(String status) {
    if (status != SpeechToText.doneStatus || _onEnd == null) return;
    _doneTimer?.cancel();
    _doneTimer = Timer(errorGrace, () => _finish(null));
  }

  void _handleError(SpeechRecognitionError error) {
    _finish(switch (error.errorMsg) {
      'error_no_match' || 'error_speech_timeout' => notHeard,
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
    _doneTimer?.cancel();
    _pauseTimer?.cancel();
    final onText = _onText;
    final onEnd = _onEnd;
    _onText = null;
    _onEnd = null;
    final text = _transcript.text;
    _transcript.clear();
    if (text.isNotEmpty) {
      onText?.call(text, true);
      onEnd?.call(null);
    } else {
      onEnd?.call(error);
    }
  }
}

/// Mendengarkan terus sampai [stop] dipanggil, walaupun pasien diam sejenak.
///
/// Pengenal suara Android selalu berhenti sendiri setelah jeda beberapa detik
/// dan batas itu tidak bisa dimatikan. Setiap kali [_inner] berhenti, kelas ini
/// menyimpan teksnya, mulai mendengarkan lagi, dan menggabungkan semuanya.
class ContinuousSpeechInput implements SpeechInput {
  ContinuousSpeechInput(this._inner);

  final SpeechInput _inner;

  /// Jeda sebelum mendengarkan lagi, supaya sesi sebelumnya selesai ditutup.
  static const restartDelay = Duration(milliseconds: 100);

  /// Mikrofon dimatikan jika tidak ada kata baru selama ini, misalnya HP
  /// ditinggal. Cukup lama untuk mengukur tensi di tengah laporan.
  static const idleLimit = Duration(minutes: 2);

  /// Sesi yang tidak memberi kabar selama ini dianggap macet dan diulang.
  static const stalledAfter = Duration(seconds: 15);

  /// Batas menunggu kata terakhir setelah [stop].
  static const stopTimeout = Duration(seconds: 3);

  /// Galat berturut-turut (di luar "tidak ada suara") sebelum menyerah.
  static const maxFailures = 3;

  void Function(String text, bool isFinal)? _onText;
  void Function(String? error)? _onEnd;

  /// Teks dari sesi yang sudah selesai, dan teks sementara sesi sekarang.
  final _parts = <String>[];
  String _partial = '';

  /// Naik setiap kali sesi [_inner] berganti, supaya kabar sesi lama diabaikan.
  int _session = 0;
  bool _stopping = false;
  bool _restarting = false;
  int _failures = 0;
  Timer? _restartTimer;
  Timer? _stalledTimer;
  Timer? _idleTimer;
  Timer? _stopTimer;

  String get _text => [..._parts, _partial].where((part) => part.isNotEmpty).join(' ');

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) async {
    _reset();
    _onText = onText;
    _onEnd = onEnd;
    _resetIdleTimer();
    final session = _session + 1;
    final ok = await _startSession();
    if (!ok && session == _session) _reset();
    return ok;
  }

  @override
  Future<void> stop() async {
    if (_onEnd == null || _stopping) return;
    _stopping = true;
    if (_restarting) {
      // Di antara dua sesi: tidak ada kata terakhir yang perlu ditunggu.
      _deliver(null);
      return;
    }
    _stopTimer = Timer(stopTimeout, _giveUpWaiting);
    await _inner.stop();
  }

  @override
  Future<void> cancel() async {
    _reset();
    await _inner.cancel();
  }

  Future<bool> _startSession() async {
    final session = ++_session;
    _restarting = false;
    final ok = await _inner.start(
      onText: (text, isFinal) {
        if (session != _session) return;
        final words = text.trim();
        if (isFinal) {
          if (words.isNotEmpty) _parts.add(words);
          _partial = '';
        } else {
          _partial = words;
        }
        if (words.isNotEmpty) {
          _failures = 0;
          _resetIdleTimer();
        }
        _watchForStall(session);
        _onText?.call(_text, false);
      },
      onEnd: (error) {
        if (session == _session) _sessionEnded(error);
      },
    );
    // Baru dihitung setelah mulai, karena pasien bisa lama menjawab dialog izin.
    if (ok && session == _session) _watchForStall(session);
    // Dibatalkan saat dialog izin masih terbuka: jangan biarkan mikrofon hidup.
    if (ok && _onEnd == null) await _inner.cancel();
    return ok;
  }

  void _sessionEnded(String? error) {
    if (_stopping) {
      _deliver(null);
      return;
    }
    final silent = error == null || error == DeviceSpeechInput.notHeard;
    if (silent) {
      _failures = 0;
    } else if (++_failures >= maxFailures) {
      _deliver(error);
      return;
    }
    // Kata yang belum sempat menjadi hasil akhir tetap disimpan.
    if (_partial.isNotEmpty) _parts.add(_partial);
    _partial = '';
    _stalledTimer?.cancel();
    _session++;
    _restarting = true;
    // Pengenal suara yang sibuk diberi waktu lebih lama setiap kali gagal.
    _restartTimer = Timer(restartDelay * (1 + 5 * _failures), _restart);
  }

  Future<void> _restart() async {
    final session = _session;
    // Android masih menganggap sesi lama aktif beberapa detik setelah hasilnya
    // keluar dan menolak sesi baru, jadi sesi lama dibatalkan dulu.
    await _inner.cancel();
    if (session != _session || _onEnd == null) return;
    final ok = await _startSession();
    if (!ok && session + 1 == _session) {
      _sessionEnded('Pengenal suara berhenti. Ketik laporannya atau coba bicara lagi.');
    }
  }

  void _watchForStall(int session) {
    _stalledTimer?.cancel();
    _stalledTimer = Timer(stalledAfter, () {
      if (session == _session) _sessionEnded(null);
    });
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(idleLimit, _giveUpWaiting);
  }

  /// Memakai teks yang sudah ada dan memastikan mikrofon mati.
  void _giveUpWaiting() {
    _deliver(null);
    unawaited(_inner.cancel());
  }

  /// Selesai: semua teks dikirim sekali sebagai hasil akhir.
  void _deliver(String? error) {
    final onText = _onText;
    final onEnd = _onEnd;
    final text = _text;
    _reset();
    if (text.isNotEmpty) {
      onText?.call(text, true);
      onEnd?.call(null);
    } else {
      onEnd?.call(error);
    }
  }

  void _reset() {
    _session++;
    _onText = null;
    _onEnd = null;
    _parts.clear();
    _partial = '';
    _stopping = false;
    _restarting = false;
    _failures = 0;
    for (final timer in [_restartTimer, _stalledTimer, _idleTimer, _stopTimer]) {
      timer?.cancel();
    }
  }
}

/// [DeviceSpeechInput] dengan batas diam lebih panjang, supaya HP yang
/// mengikutinya lebih jarang memulai ulang di tengah laporan.
class _PatientSpeechInput implements SpeechInput {
  _PatientSpeechInput(this._device);

  final DeviceSpeechInput _device;

  @override
  Future<bool> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(String? error) onEnd,
  }) => _device.start(onText: onText, onEnd: onEnd, listenFor: null, pauseFor: const Duration(seconds: 10));

  @override
  Future<void> stop() => _device.stop();

  @override
  Future<void> cancel() => _device.cancel();
}

/// Satu pengenal suara untuk seluruh aplikasi: paket speech_to_text hanya
/// menerima satu pendengar.
final _device = DeviceSpeechInput();

/// Untuk jawaban pendek: selesai sendiri saat pasien diam.
final SpeechInput speechInput = _device;

/// Untuk laporan panjang: selesai hanya saat pasien menekan tombol.
final SpeechInput longSpeechInput = ContinuousSpeechInput(_PatientSpeechInput(_device));
