/// Asal jawaban AI-5.
enum AnswerSource {
  /// Dibaca dari etiket atau brosur yang difoto.
  label,

  /// Pengetahuan umum AI, karena etiketnya tidak ada atau tidak memuatnya.
  general,

  /// AI tidak menjawab: pasien diarahkan ke apoteker.
  pharmacist,
}

/// Jawaban AI-5 Penjelasan obat.
class MedicineAnswer {
  const MedicineAnswer(this.text, {required this.source});

  /// Dipakai kalau Edge Function mengirim jawaban kosong.
  static const unknown = 'Saya tidak punya informasi yang pasti soal itu. Silakan tanyakan ke apoteker.';

  final String text;
  final AnswerSource source;

  factory MedicineAnswer.fromAi(Map<String, dynamic> json) {
    final text = json['jawaban'] is String ? (json['jawaban'] as String).trim() : '';
    if (text.isEmpty) return const MedicineAnswer(unknown, source: AnswerSource.pharmacist);
    return MedicineAnswer(
      text,
      source: json['tercantum'] == true
          ? AnswerSource.label
          : json['sumber'] == 'umum'
          ? AnswerSource.general
          : AnswerSource.pharmacist,
    );
  }
}

/// Ringkasan satu obat (AI-5): kegunaan, cara minum, efek samping, dan hal
/// yang perlu diperhatikan.
class MedicineSummary {
  const MedicineSummary({
    required this.known,
    this.name = '',
    this.uses = '',
    this.howToTake = '',
    this.sideEffects = const [],
    this.cautions = const [],
    this.fromLabel = const {},
  });

  /// False kalau AI tidak yakin obat apa ini; isi lainnya kosong.
  final bool known;
  final String name;
  final String uses;
  final String howToTake;
  final List<String> sideEffects;
  final List<String> cautions;

  /// Kolom yang dibaca dari etiket, memakai nama kolom Edge Function
  /// (misalnya `cara_minum`). Yang tidak ada di sini adalah informasi umum.
  final Set<String> fromLabel;

  factory MedicineSummary.fromAi(Map<String, dynamic> json) {
    String text(String key) => json[key] is String ? (json[key] as String).trim() : '';
    List<String> items(String key) => [
      for (final item in json[key] is List ? json[key] as List : const [])
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final uses = text('kegunaan');
    return MedicineSummary(
      known: json['dikenal'] == true && uses.isNotEmpty,
      name: text('nama'),
      uses: uses,
      howToTake: text('cara_minum'),
      sideEffects: items('efek_samping'),
      cautions: items('perhatian'),
      fromLabel: items('dari_etiket').toSet(),
    );
  }

  /// Kalimat yang dibacakan ke pasien.
  String get speech => [
    if (name.isNotEmpty) '$name.',
    uses,
    howToTake,
    if (sideEffects.isNotEmpty) 'Efek samping yang umum: ${sideEffects.join(', ')}.',
    ...cautions,
    if (fromLabel.isEmpty) 'Ini informasi umum. Dosisnya ikuti etiket atau anjuran dokter.',
  ].where((part) => part.isNotEmpty).join(' ');
}

/// Contoh pertanyaan yang sering diajukan tentang obat.
const medicineQuestionExamples = [
  'Obat ini untuk apa?',
  'Diminum sebelum atau sesudah makan?',
  'Kalau lupa minum, bagaimana?',
  'Apa efek sampingnya?',
];
