/// Maksud jawaban pasien saat diingatkan minum obat (fitur AI-2).
///
/// Nilainya sama dengan kolom `maksud` dari Edge Function `ai`
/// (`lapor_suara`), kecuali [tidakJelas] yang di sana ditulis `tidak_jelas`.
enum VoiceIntent {
  sudah('Sudah minum'),
  tunda('Tunda'),
  lewati('Lewati'),
  keluhan('Ada keluhan'),
  tidakJelas('Belum jelas');

  const VoiceIntent(this.label);

  final String label;

  static VoiceIntent fromAi(Object? value) => switch (value) {
    'sudah' => sudah,
    'tunda' => tunda,
    'lewati' => lewati,
    'keluhan' => keluhan,
    _ => tidakJelas,
  };
}

/// Jawaban pasien yang sudah dipahami: dari kata kunci di HP atau dari AI.
class VoiceAnswer {
  const VoiceAnswer({
    required this.intent,
    required this.transcript,
    this.complaint,
    this.fromAi = false,
  });

  final VoiceIntent intent;

  /// Kalimat yang terdengar (atau diketik) apa adanya.
  final String transcript;

  /// Isi keluhan, hanya untuk [VoiceIntent.keluhan].
  final String? complaint;

  /// True jika dipahami oleh AI, false jika cukup dicocokkan dengan kata
  /// kunci di HP (tanpa memakai kuota AI).
  final bool fromAi;

  /// Dari hasil Edge Function: `{"maksud", "tunda_menit", "keluhan"}`.
  ///
  /// `tunda_menit` sengaja tidak dipakai: catat minum (D4) dan dashboard
  /// klinik menganggap dosis yang ditunda terlewat 1 jam setelah ditunda,
  /// jadi pengingat ulang selalu 30 menit, sama dengan tombol Tunda.
  factory VoiceAnswer.fromAi(Map<String, dynamic> json, String transcript) {
    final intent = VoiceIntent.fromAi(json['maksud']);
    final complaint = json['keluhan'];
    return VoiceAnswer(
      intent: intent,
      transcript: transcript,
      complaint: intent == VoiceIntent.keluhan
          ? (complaint is String && complaint.trim().isNotEmpty ? complaint.trim() : transcript.trim())
          : null,
      fromAi: true,
    );
  }
}

/// Kata yang boleh muncul di jawaban mana pun tanpa mengubah maksudnya.
const _commonFillers = {
  'ya', 'iya', 'yes', 'oke', 'ok', 'okey', 'nggih', 'inggih', 'enggih', 'muhun',
  'saya', 'aku', 'sy', 'gue', 'gua', 'kulo', 'abdi',
  'minum', 'diminum', 'obat', 'obatnya', 'tablet', 'kapsul',
  'kok', 'nih', 'dong', 'deh', 'sih', 'lho', 'loh', 'kan', 'mah', 'teh', 'tah',
  'kak', 'bu', 'pak', 'nak', 'mas', 'mbak', 'dik', 'ibu', 'bapak', 'nduk', 'le',
  'makasih', 'terima', 'kasih', 'alhamdulillah',
};

const _takenWords = {
  'sudah', 'udah', 'sdh', 'udh', 'dah', 'wis', 'uwis', 'wes', 'uwes', 'sampun',
  'geus', 'atos', 'beres',
};
const _takenFillers = {'tadi', 'barusan', 'baru', 'saja', 'aja', 'kok'};

const _laterWords = {
  'nanti', 'ntar', 'entar', 'ntaran', 'bentar', 'sebentar', 'tunda', 'tunggu',
  'belum', 'blm', 'durung', 'dereng', 'acan',
};
const _laterFillers = {
  'habis', 'abis', 'setelah', 'sesudah', 'makan', 'sarapan', 'mandi', 'sholat',
  'salat', 'shalat', 'dulu', 'lagi', 'menit', 'jam', 'sejam', 'setengah',
  'dalam', 'yang', 'ya', 'mau', 'teu', 'saja', 'aja',
};

const _skipWords = {'lewati', 'lewatin', 'lewatkan', 'skip'};
const _skipFillers = {'dulu', 'hari', 'ini', 'kali', 'saja', 'aja', 'yang', 'sekarang'};

/// Jawaban sederhana yang bisa dipahami di HP tanpa AI, supaya kuota AI
/// hanya dipakai untuk kalimat yang tidak jelas.
///
/// Sengaja hati-hati: hanya cocok jika semua kata termasuk kata kunci atau
/// kata pengisi untuk satu maksud saja. Kalimat seperti "obatnya sudah habis",
/// "tidak mau", atau "pusing, jadi belum" mengembalikan null dan dikirim ke AI.
VoiceAnswer? matchVoiceKeywords(String text) {
  final words = normalizeSpeech(text).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty || words.length > 8) return null;

  VoiceIntent? match(Set<String> keywords, Set<String> fillers, VoiceIntent intent) {
    final hasKeyword = words.any(keywords.contains);
    final onlyKnown = words.every(
      (w) => keywords.contains(w) || fillers.contains(w) || _commonFillers.contains(w) || _isNumber(w),
    );
    return hasKeyword && onlyKnown ? intent : null;
  }

  final matches = [
    match(_takenWords, _takenFillers, VoiceIntent.sudah),
    match(_laterWords, _laterFillers, VoiceIntent.tunda),
    match(_skipWords, _skipFillers, VoiceIntent.lewati),
  ].whereType<VoiceIntent>().toList();

  // Angka hanya wajar untuk "nanti 10 menit lagi".
  if (matches.length != 1) return null;
  final intent = matches.single;
  if (intent != VoiceIntent.tunda && words.any(_isNumber)) return null;
  return VoiceAnswer(intent: intent, transcript: text.trim());
}

const _notYetWords = {
  'belum', 'blm', 'tidak', 'tdk', 'nggak', 'ngga', 'gak', 'ga', 'enggak', 'engga', 'tak', 'ndak',
  'durung', 'dereng', 'ora', 'acan', 'teu',
};

/// True jika kalimat menyebut obat sudah diminum ("sudah, tapi agak mual"),
/// dipakai untuk memilih tombol utama saat pasien melaporkan keluhan.
bool mentionsTaken(String text) {
  final words = normalizeSpeech(text).split(' ');
  return words.any(_takenWords.contains) && !words.any(_notYetWords.contains);
}

/// True jika kalimat menyebut angka tensi atau gula darah ("tensi saya
/// 132/80"), yang dicatat lewat lapor bebas, bukan sebagai jawaban dosis.
bool mentionsMeasurement(String text) {
  final value = text.toLowerCase();
  return value.contains(RegExp(r'\d{2}')) && value.contains(RegExp(r'\b(tensi|tekanan darah|gula)'));
}

bool _isNumber(String word) => RegExp(r'^\d{1,3}$').hasMatch(word);

/// Huruf kecil, tanpa tanda baca, dan huruf yang diulang-ulang dirapikan
/// ("Sudahhh!!" → "sudah").
String normalizeSpeech(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .replaceAllMapped(RegExp(r'([a-z])\1{2,}'), (m) => m[1]!)
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
