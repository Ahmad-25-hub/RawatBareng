import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/medicine_answer.dart';
import '../../services/ai_service.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/speech_service.dart';
import '../../services/voice_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'label_scan_flow.dart';

/// Nama obat yang sedang diminum pasien, untuk pilihan cepat di lembar ini.
List<String> activeMedicineNames(String patientId) =>
    {for (final schedule in medicationSchedules.activeOf(patientId)) schedule.displayName}.toList();

/// Membuka "Ringkasan & tanya obat" (fitur AI-5), untuk pasien dan keluarga.
///
/// [medicineName] langsung terisi; [medicines] tampil sebagai pilihan. Hanya
/// nama obat dan foto etiket yang dikirim ke AI, tidak pernah nama pasien.
/// [autoRead] false untuk keluarga: jawaban dibacakan hanya kalau diminta.
Future<void> showMedicineQuestionSheet(
  BuildContext context, {
  String? medicineName,
  List<String> medicines = const [],
  bool autoRead = true,
  AiService? ai,
  SpeechInput? speech,
  PickPhoto pickPhoto = pickLabelPhoto,
  Future<void> Function(String text)? speak,
  Future<void> Function()? stopSpeaking,
}) async {
  // Pengingat yang sedang dibacakan dihentikan supaya tidak bertabrakan.
  await (stopSpeaking ?? voice.stop)();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => MedicineQuestionSheet(
      medicineName: medicineName,
      medicines: medicines,
      autoRead: autoRead,
      ai: ai,
      speech: speech,
      pickPhoto: pickPhoto,
      speak: speak,
      stopSpeaking: stopSpeaking,
    ),
  );
}

enum _Stage { choose, ask, thinking, summary, answer }

/// Pilih atau ketik nama obat, lalu lihat ringkasannya atau bertanya dengan
/// suara atau ketikan. Etiket tidak wajib; kalau difoto, jawabannya diambil
/// dari situ dulu. Informasi umum selalu diberi tanda dan tanpa angka dosis.
class MedicineQuestionSheet extends StatefulWidget {
  const MedicineQuestionSheet({
    super.key,
    this.medicineName,
    this.medicines = const [],
    this.autoRead = true,
    this.ai,
    this.speech,
    this.pickPhoto = pickLabelPhoto,
    this.speak,
    this.stopSpeaking,
  });

  final String? medicineName;
  final List<String> medicines;
  final bool autoRead;
  final AiService? ai;
  final SpeechInput? speech;
  final PickPhoto pickPhoto;
  final Future<void> Function(String text)? speak;
  final Future<void> Function()? stopSpeaking;

  @override
  State<MedicineQuestionSheet> createState() => _MedicineQuestionSheetState();
}

class _MedicineQuestionSheetState extends State<MedicineQuestionSheet> {
  late final _medicine = TextEditingController(text: widget.medicineName);
  final _question = TextEditingController();
  _Stage _stage = _Stage.choose;

  /// Tahap yang dibuka lagi kalau AI gagal atau dibatalkan.
  _Stage _before = _Stage.choose;
  Uint8List? _photo;
  String? _message;
  MedicineAnswer? _answer;
  MedicineSummary? _summary;
  String _asked = '';
  bool _listening = false;

  /// Hasil AI dari pertanyaan lama (setelah Batal) diabaikan.
  int _attempt = 0;

  AiService get _ai => widget.ai ?? aiService;
  SpeechInput get _speech => widget.speech ?? speechInput;

  Future<void> _speak(String text) => (widget.speak ?? voice.speak)(text);
  Future<void> _stopSpeaking() => (widget.stopSpeaking ?? voice.stop)();

  @override
  void dispose() {
    _attempt++;
    unawaited(_speech.cancel());
    unawaited(_stopSpeaking());
    _medicine.dispose();
    _question.dispose();
    super.dispose();
  }

  String get _medicineName => _medicine.text.trim();

  /// Contoh: "Amlodipin 5 mg", atau "Obat di foto" kalau namanya tidak diisi.
  String get _title => _medicineName.isEmpty ? 'Obat di foto' : _medicineName;

  void _choose(String name) {
    setState(() {
      // Foto etiket obat sebelumnya tidak dipakai untuk obat lain.
      if (name != _medicineName) _photo = null;
      _medicine.text = name;
      _message = null;
    });
  }

  bool _hasMedicine() {
    if (_medicineName.isNotEmpty || _photo != null) return true;
    setState(() => _message = 'Pilih atau ketik nama obatnya dulu, atau foto etiketnya.');
    return false;
  }

  Future<void> _pick(ImageSource source) async {
    Uint8List? photo;
    try {
      photo = await widget.pickPhoto(source);
    } catch (error) {
      debugPrint('Foto etiket tidak bisa diambil: $error');
      if (mounted) setState(() => _message = 'Foto tidak bisa diambil. Periksa izin kamera atau pilih dari galeri.');
      return;
    }
    if (!mounted || photo == null) return;
    setState(() {
      _photo = photo;
      _message = null;
    });
  }

  Future<void> _listen() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    await _stopSpeaking();
    setState(() {
      _listening = true;
      _message = null;
    });
    final started = await _speech.start(
      onText: (text, isFinal) {
        if (!mounted) return;
        setState(() {
          _question.text = text;
          if (isFinal) _listening = false;
        });
      },
      onEnd: (error) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          if (error != null) _message = error;
        });
      },
    );
    if (!started && mounted) {
      setState(() {
        _listening = false;
        _message = 'Pengenal suara tidak tersedia di HP ini. Ketik pertanyaannya.';
      });
    }
  }

  Future<void> _ask([String? text]) async {
    final question = (text ?? _question.text).trim();
    if (question.isEmpty) {
      setState(() => _message = 'Tulis atau ucapkan pertanyaannya dulu.');
      return;
    }
    if (_listening) unawaited(_speech.cancel());
    _question.text = question;
    _listening = false;
    await _askAi('"$question"', () async {
      final answer = await _ai.explainMedicine(question, medicine: _medicineName, photo: _photo);
      return () {
        _answer = answer;
        _stage = _Stage.answer;
        if (widget.autoRead) unawaited(_speak(answer.text));
      };
    });
  }

  Future<void> _summarize() async {
    if (!_hasMedicine()) return;
    FocusScope.of(context).unfocus();
    await _askAi('Ringkasan $_title', () async {
      final summary = await _ai.summarizeMedicine(medicine: _medicineName, photo: _photo);
      return () {
        _summary = summary;
        _stage = _Stage.summary;
        if (widget.autoRead && summary.known) unawaited(_speak(summary.speech));
      };
    });
  }

  /// Menampilkan tahap tunggu, lalu menjalankan hasil [request] di setState.
  Future<void> _askAi(String asked, Future<VoidCallback> Function() request) async {
    final attempt = ++_attempt;
    setState(() {
      _before = _stage == _Stage.thinking ? _before : _stage;
      _asked = asked;
      _stage = _Stage.thinking;
      _message = null;
    });
    String? failure;
    try {
      final show = await request();
      if (mounted && attempt == _attempt) setState(show);
      return;
    } on AiException catch (error) {
      failure = error.message;
    } catch (error) {
      debugPrint('Penjelasan obat gagal: $error');
      failure = 'AI belum bisa menjawab. Coba lagi, atau tanyakan ke apoteker.';
    }
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _stage = _before;
      _message = failure;
    });
  }

  void _cancel() {
    _attempt++;
    setState(() => _stage = _before);
  }

  void _askAgain() {
    unawaited(_stopSpeaking());
    _question.clear();
    setState(() {
      _answer = null;
      _message = null;
      _stage = _Stage.ask;
    });
  }

  void _changeMedicine() {
    if (_listening) unawaited(_speech.cancel());
    unawaited(_stopSpeaking());
    setState(() {
      _listening = false;
      _stage = _Stage.choose;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SoftIcon(Icons.auto_awesome_rounded, color: AppColors.pink, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Ringkasan & tanya obat', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text(
                        _stage == _Stage.choose ? 'Dibantu AI, etiket tidak wajib' : _title,
                        style: const TextStyle(color: AppColors.textSoft),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ...switch (_stage) {
              _Stage.choose => _chooseStage(),
              _Stage.ask => _askStage(),
              _Stage.thinking => _thinkingStage(),
              _Stage.summary => _summaryStage(),
              _Stage.answer => _answerStage(),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _chooseStage() => [
    if (widget.medicines.isNotEmpty) ...[
      const Text('Obat yang sedang diminum', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final name in widget.medicines)
            ChoiceChip(label: Text(name), selected: name == _medicineName, onSelected: (_) => _choose(name)),
        ],
      ),
      const SizedBox(height: 14),
    ],
    TextField(
      key: const Key('question-medicine'),
      controller: _medicine,
      maxLength: 100,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() => _message = null),
      decoration: InputDecoration(
        labelText: widget.medicines.isEmpty ? 'Nama obat' : 'Atau ketik nama obat',
        hintText: 'Contoh: Amlodipin 5 mg',
        counterText: '',
      ),
    ),
    const SizedBox(height: 14),
    if (_photo == null) ...[
      const Text(
        'Punya etiket atau brosurnya? Foto supaya hasilnya lebih akurat. Tidak wajib. Tutupi nama pasien bila ada.',
        style: TextStyle(color: AppColors.textSoft, height: 1.4),
      ),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            key: const Key('question-camera'),
            onPressed: () => _pick(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Foto etiket'),
          ),
          TextButton.icon(
            key: const Key('question-gallery'),
            onPressed: () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Dari galeri'),
          ),
        ],
      ),
    ] else
      _sourceRow(
        action: TextButton(onPressed: () => setState(() => _photo = null), child: const Text('Hapus foto')),
      ),
    if (_message != null) _Message(_message!),
    const SizedBox(height: 12),
    FilledButton.icon(
      key: const Key('question-summary'),
      onPressed: _summarize,
      icon: const Icon(Icons.auto_awesome_rounded),
      label: const Text('Lihat ringkasan'),
    ),
    const SizedBox(height: 10),
    OutlinedButton.icon(
      key: const Key('question-own'),
      onPressed: () {
        if (_hasMedicine()) setState(() => _stage = _Stage.ask);
      },
      icon: const Icon(Icons.help_outline_rounded),
      label: const Text('Tanya sendiri'),
    ),
  ];

  /// Baris yang menunjukkan apakah foto etiket dipakai.
  Widget _sourceRow({required Widget action}) {
    const placeholder = SoftIcon(Icons.medication_rounded, color: AppColors.primary, size: 48);
    return Row(
      children: [
        if (_photo == null)
          placeholder
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              _photo!,
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _photo == null ? 'Tanpa etiket: jawaban umum' : 'Foto etiket siap',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        action,
      ],
    );
  }

  List<Widget> _summaryStage() {
    final summary = _summary!;
    if (!summary.known) {
      return [
        const InfoNote(
          icon: Icons.local_pharmacy_rounded,
          text: 'Obat ini belum dikenali. Periksa ejaan namanya, foto etiketnya, atau tanyakan ke apoteker.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('question-change'),
          onPressed: _changeMedicine,
          child: const Text('Ganti nama atau foto'),
        ),
      ];
    }
    bool? fromLabel(String key) => _photo == null ? null : summary.fromLabel.contains(key);
    return [
      if (_medicineName.isEmpty && summary.name.isNotEmpty) ...[
        Text(summary.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
      ],
      _Section(Icons.healing_rounded, 'Kegunaan', summary.uses, fromLabel: fromLabel('kegunaan')),
      if (summary.howToTake.isNotEmpty)
        _Section(Icons.restaurant_rounded, 'Cara minum', summary.howToTake, fromLabel: fromLabel('cara_minum')),
      if (summary.sideEffects.isNotEmpty)
        _Section(
          Icons.sick_outlined,
          'Efek samping yang umum',
          summary.sideEffects.map((item) => '• $item').join('\n'),
          fromLabel: fromLabel('efek_samping'),
        ),
      if (summary.cautions.isNotEmpty)
        _Section(
          Icons.warning_amber_rounded,
          'Perlu diperhatikan',
          summary.cautions.map((item) => '• $item').join('\n'),
          fromLabel: fromLabel('perhatian'),
        ),
      if (_photo == null)
        _GeneralNote(hasPhoto: false, onAddLabel: _changeMedicine)
      else
        const Text(
          'Jangan mengubah dosis tanpa bertanya ke dokter.',
          style: TextStyle(color: AppColors.textSoft, fontSize: 13),
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('summary-read'),
              onPressed: () => _speak(summary.speech),
              icon: const Icon(Icons.volume_up_rounded),
              label: const FittedBox(child: Text('Bacakan')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              key: const Key('summary-ask'),
              onPressed: _askAgain,
              icon: const Icon(Icons.help_outline_rounded),
              label: const FittedBox(child: Text('Tanya lagi')),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _askStage() => [
    _sourceRow(action: TextButton(onPressed: _changeMedicine, child: const Text('Ganti'))),
    const SizedBox(height: 14),
    TextField(
      key: const Key('question-field'),
      controller: _question,
      minLines: 1,
      maxLines: 3,
      maxLength: 300,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _ask(),
      decoration: InputDecoration(
        hintText: 'Contoh: Obat ini untuk apa?',
        suffixIcon: IconButton(
          key: const Key('question-mic'),
          tooltip: _listening ? 'Selesai bicara' : 'Tanya dengan suara',
          onPressed: _listen,
          icon: Icon(_listening ? Icons.stop_circle_rounded : Icons.mic_rounded, color: AppColors.primary),
        ),
      ),
    ),
    if (_listening)
      const Text('Mendengarkan… silakan bertanya.', style: TextStyle(color: AppColors.primary)),
    if (_message != null) _Message(_message!),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final example in medicineQuestionExamples)
          ActionChip(label: Text(example), onPressed: () => _ask(example)),
      ],
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      key: const Key('question-send'),
      onPressed: _ask,
      icon: const Icon(Icons.send_rounded),
      label: const Text('Tanya'),
    ),
  ];

  List<Widget> _thinkingStage() => [
    const SizedBox(height: 8),
    const Center(child: CircularProgressIndicator()),
    const SizedBox(height: 16),
    const Text(
      'AI sedang menyusun jawaban…',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 6),
    Text(
      _asked,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.textSoft, fontStyle: FontStyle.italic),
    ),
    const SizedBox(height: 12),
    TextButton(onPressed: _cancel, child: const Text('Batal')),
  ];

  List<Widget> _answerStage() {
    final answer = _answer!;
    final (icon, color) = switch (answer.source) {
      AnswerSource.label => (Icons.menu_book_rounded, AppColors.green),
      AnswerSource.general => (Icons.lightbulb_outline_rounded, AppColors.blue),
      AnswerSource.pharmacist => (Icons.local_pharmacy_rounded, AppColors.orange),
    };
    return [
      Text(
        _asked,
        style: const TextStyle(color: AppColors.textSoft, fontStyle: FontStyle.italic),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                answer.text,
                key: const Key('question-answer'),
                style: const TextStyle(fontSize: 17, height: 1.4),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      if (answer.source == AnswerSource.general)
        _GeneralNote(hasPhoto: _photo != null, onAddLabel: _changeMedicine)
      else
        Text(
          answer.source == AnswerSource.label
              ? 'Jawaban diambil dari etiket. Jangan mengubah dosis tanpa bertanya ke dokter.'
              : 'Apoteker atau dokter bisa menjawab ini dengan pasti.',
          style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
        ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('question-read-again'),
              onPressed: () => _speak(answer.text),
              icon: const Icon(Icons.volume_up_rounded),
              label: const FittedBox(child: Text('Bacakan lagi')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              key: const Key('question-again'),
              onPressed: _askAgain,
              icon: const Icon(Icons.help_outline_rounded),
              label: const FittedBox(child: Text('Tanya lagi')),
            ),
          ),
        ],
      ),
    ];
  }
}

/// Satu bagian ringkasan. [fromLabel] null kalau tidak ada foto etiket.
class _Section extends StatelessWidget {
  const _Section(this.icon, this.title, this.text, {this.fromLabel});

  final IconData icon;
  final String title;
  final String text;
  final bool? fromLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (fromLabel != null)
                      StatusChip(
                        fromLabel! ? 'Dari etiket' : 'Informasi umum',
                        color: fromLabel! ? AppColors.green : AppColors.blue,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(fontSize: 16, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Penanda bahwa isinya informasi umum, dengan ajakan memotret etiket.
class _GeneralNote extends StatelessWidget {
  const _GeneralNote({required this.hasPhoto, required this.onAddLabel});

  final bool hasPhoto;
  final VoidCallback onAddLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoNote(
          icon: Icons.info_outline_rounded,
          text: hasPhoto
              ? 'Ini informasi umum karena tidak tertulis di etiket. Untuk dosis, ikuti etiket atau anjuran dokter.'
              : 'Ini informasi umum. Hasilnya lebih akurat kalau ada foto etiket atau brosurnya. '
                    'Untuk dosis, ikuti etiket atau anjuran dokter.',
        ),
        if (!hasPhoto)
          TextButton.icon(
            key: const Key('question-add-label'),
            onPressed: onAddLabel,
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Tambah foto etiket'),
          ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        key: const Key('question-message'),
        style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600),
      ),
    );
  }
}
