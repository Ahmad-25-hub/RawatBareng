/// Menyusun teks satu sesi pengenal suara dari hasil sementara yang berganti-ganti.
///
/// Biasanya setiap hasil sementara berisi seluruh kalimat dari awal. Di sebagian
/// HP Android, setelah pasien diam sebentar hasilnya mulai lagi dari kosong dan
/// hanya berisi kalimat baru, tanpa sesi ditutup. Kelas ini membedakan kalimat
/// baru dari perbaikan kalimat lama, supaya kata sebelum jeda tidak hilang.
class SpeechTranscript {
  final _segments = <String>[];
  String _current = '';

  /// Semua kata yang sudah terdengar.
  String get text => [..._segments, _current].where((part) => part.isNotEmpty).join(' ');

  void clear() {
    _segments.clear();
    _current = '';
  }

  /// Menerima hasil terbaru. [afterPause] true jika pasien sempat diam
  /// sebelumnya; [segmentEnd] true jika HP menandai kalimat ini selesai.
  void add(String words, {bool afterPause = false, bool segmentEnd = false}) {
    final next = words.trim();
    if (next.isNotEmpty) {
      if (_current.isNotEmpty && _startsOver(_current, next, afterPause: afterPause)) {
        _segments.add(_current);
      }
      _dropRepeated(next);
      _current = next;
    }
    if (segmentEnd && _current.isNotEmpty) {
      _segments.add(_current);
      _current = '';
    }
  }

  /// Sebagian HP mengirim ulang kalimat yang sudah disimpan, misalnya hasil
  /// akhir yang berisi semuanya. Simpanan yang terulang dibuang.
  void _dropRepeated(String next) {
    final words = _words(next);
    for (var i = 0; i < _segments.length; i++) {
      final saved = _words(_segments.skip(i).join(' '));
      if (_repeats(saved, words)) {
        _segments.removeRange(i, _segments.length);
        return;
      }
    }
  }

  static bool _repeats(List<String> saved, List<String> next) {
    final start = next.take(saved.length + 1).toList();
    // Angka harus sama persis: "tensi 130/80" dan "tensi 140/90" dua catatan.
    if (saved.where(_hasDigit).any((word) => !start.contains(word))) return false;
    return _shared(saved, start) >= saved.length * 0.8;
  }

  /// True jika [next] kalimat baru, bukan perbaikan dari [old].
  static bool _startsOver(String old, String next, {required bool afterPause}) {
    final before = _words(old);
    final after = _words(next);
    // "gula darah 110" lalu "gula": angka yang sudah jadi tidak hilang lagi.
    if (before.any(_hasDigit) && !after.any(_hasDigit) && after.length < before.length) return true;

    // Angka sering ditulis ulang ("seratus tiga puluh" menjadi "130"), jadi
    // yang dibandingkan kata lainnya.
    final beforeWords = before.where((word) => !_isNumber(word)).toList();
    final afterWords = after.where((word) => !_isNumber(word)).toList();
    if (beforeWords.isEmpty) {
      return afterPause && before.every(_hasDigit) && !after.any((word) => before.any(word.startsWith));
    }
    // Perbaikan tetap memuat sebagian besar kata lama.
    if (_shared(beforeWords, afterWords) >= beforeWords.length * 0.5) return false;
    return afterPause || (before.length >= 3 && after.length < before.length);
  }

  /// Banyaknya kata yang sama dengan urutan yang sama.
  static int _shared(List<String> a, List<String> b) {
    var row = List.filled(b.length + 1, 0);
    for (final word in a) {
      final next = List.filled(b.length + 1, 0);
      for (var j = 0; j < b.length; j++) {
        next[j + 1] = _same(word, b[j]) ? row[j] + 1 : (row[j + 1] > next[j] ? row[j + 1] : next[j]);
      }
      row = next;
    }
    return row.last;
  }

  /// "uda", "udah", dan "sudah" dianggap kata yang sama.
  static bool _same(String a, String b) {
    if (a == b) return true;
    if (_hasDigit(a) || _hasDigit(b)) return false;
    final (short, long) = a.length < b.length ? (a, b) : (b, a);
    return short.length >= 3 && long.contains(short);
  }

  static List<String> _words(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9/.,\s]'), ' ')
      .split(RegExp(r'\s+'))
      .map((word) => word.replaceAll(RegExp(r'^[/.,]+|[/.,]+$'), ''))
      .where((word) => word.isNotEmpty)
      .toList();

  static bool _hasDigit(String word) => word.contains(RegExp(r'\d'));

  static bool _isNumber(String word) => _hasDigit(word) || _numberWords.contains(word);

  static const _numberWords = {
    'nol', 'satu', 'dua', 'tiga', 'empat', 'lima', 'enam', 'tujuh', 'delapan', 'sembilan', //
    'sepuluh', 'sebelas', 'belas', 'puluh', 'seratus', 'ratus', 'per', 'koma', 'titik',
  };
}
