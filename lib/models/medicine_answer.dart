/// Jawaban AI-5 Penjelasan obat.
///
/// AI hanya boleh menjawab dari etiket atau brosur yang difoto. Jika
/// jawabannya tidak tertulis di sana, [listed] bernilai false dan pasien
/// diarahkan ke apoteker.
class MedicineAnswer {
  const MedicineAnswer(this.text, {required this.listed});

  /// Jawaban tetap dari Edge Function saat informasi tidak ada di etiket.
  static const notListed = 'Informasi itu tidak tercantum di etiket. Silakan tanyakan ke apoteker.';

  final String text;
  final bool listed;

  factory MedicineAnswer.fromAi(Map<String, dynamic> json) {
    final text = json['jawaban'] is String ? (json['jawaban'] as String).trim() : '';
    final listed = json['tercantum'] == true && text.isNotEmpty;
    return MedicineAnswer(text.isEmpty ? notListed : text, listed: listed);
  }
}

/// Contoh pertanyaan yang biasanya tertulis di etiket atau brosur.
const medicineQuestionExamples = [
  'Obat ini untuk apa?',
  'Diminum sebelum atau sesudah makan?',
  'Kalau lupa minum, bagaimana?',
  'Apa efek sampingnya?',
];
