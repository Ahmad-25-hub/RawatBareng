import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/medicine_answer.dart';
import '../../services/ai_service.dart';
import '../../services/speech_service.dart';
import '../../services/voice_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'label_scan_flow.dart';

/// Membuka "Tanya soal obat" (fitur AI-5).
///
/// [medicineName] hanya ditampilkan sebagai judul; jawaban AI selalu diambil
/// dari foto etiket atau brosur, bukan dari data aplikasi.
Future<void> showMedicineQuestionSheet(
  BuildContext context, {
  String? medicineName,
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
      ai: ai,
      speech: speech,
      pickPhoto: pickPhoto,
      speak: speak,
      stopSpeaking: stopSpeaking,
    ),
  );
}

enum _Stage { photo, ask, thinking, answer }

/// Pasien memotret etiket atau brosur, lalu bertanya dengan suara atau
/// ketikan. Jawaban AI dibacakan. Yang tidak tertulis di etiket dijawab
/// "tanyakan ke apoteker".
class MedicineQuestionSheet extends StatefulWidget {
  const MedicineQuestionSheet({
    super.key,
    this.medicineName,
    this.ai,
    this.speech,
    this.pickPhoto = pickLabelPhoto,
    this.speak,
    this.stopSpeaking,
  });

  final String? medicineName;
  final AiService? ai;
  final SpeechInput? speech;
  final PickPhoto pickPhoto;
  final Future<void> Function(String text)? speak;
  final Future<void> Function()? stopSpeaking;

  @override
  State<MedicineQuestionSheet> createState() => _MedicineQuestionSheetState();
}

class _MedicineQuestionSheetState extends State<MedicineQuestionSheet> {
  final _question = TextEditingController();
  _Stage _stage = _Stage.photo;
  Uint8List? _photo;
  String? _message;
  MedicineAnswer? _answer;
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
    _question.dispose();
    super.dispose();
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
      _stage = _Stage.ask;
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
    final attempt = ++_attempt;
    setState(() {
      _question.text = question;
      _asked = question;
      _listening = false;
      _stage = _Stage.thinking;
      _message = null;
    });
    String? failure;
    try {
      final answer = await _ai.explainMedicine(question, photo: _photo);
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _answer = answer;
        _stage = _Stage.answer;
      });
      unawaited(_speak(answer.text));
      return;
    } on AiException catch (error) {
      failure = error.message;
    } catch (error) {
      debugPrint('Penjelasan obat gagal: $error');
      failure = 'AI belum bisa menjawab. Coba lagi, atau tanyakan ke apoteker.';
    }
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _stage = _Stage.ask;
      _message = failure;
    });
  }

  void _cancel() {
    _attempt++;
    setState(() => _stage = _Stage.ask);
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

  void _changePhoto() {
    unawaited(_stopSpeaking());
    setState(() {
      _stage = _Stage.photo;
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
                      const Text('Tanya soal obat', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text(
                        widget.medicineName ?? 'Dijawab hanya dari etiket atau brosur',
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
              _Stage.photo => _photoStage(),
              _Stage.ask => _askStage(),
              _Stage.thinking => _thinkingStage(),
              _Stage.answer => _answerStage(),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _photoStage() => [
    const Text(
      'Foto dulu etiket dari apotek atau brosur obatnya. AI hanya menjawab dari tulisan di situ.',
      style: TextStyle(fontSize: 16, height: 1.4),
    ),
    const SizedBox(height: 12),
    const _Tip(Icons.center_focus_strong_rounded, 'Foto dari dekat, tulisan jelas dan tidak terpotong.'),
    const _Tip(Icons.privacy_tip_outlined, 'Tutupi nama pasien di etiket bila ada.'),
    if (_message != null) _Message(_message!),
    const SizedBox(height: 12),
    FilledButton.icon(
      key: const Key('question-camera'),
      onPressed: () => _pick(ImageSource.camera),
      icon: const Icon(Icons.photo_camera_outlined),
      label: const Text('Ambil foto'),
    ),
    const SizedBox(height: 10),
    OutlinedButton.icon(
      key: const Key('question-gallery'),
      onPressed: () => _pick(ImageSource.gallery),
      icon: const Icon(Icons.photo_library_outlined),
      label: const Text('Pilih dari galeri'),
    ),
  ];

  List<Widget> _askStage() => [
    Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            _photo!,
            width: 56,
            height: 56,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 56,
              height: 56,
              color: AppColors.primarySoft,
              child: const Icon(Icons.image_rounded, color: AppColors.primary),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Text('Foto etiket siap', style: TextStyle(fontWeight: FontWeight.w600))),
        TextButton(onPressed: _changePhoto, child: const Text('Ganti foto')),
      ],
    ),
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
      'AI sedang membaca etiket…',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 6),
    Text(
      '"$_asked"',
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.textSoft, fontStyle: FontStyle.italic),
    ),
    const SizedBox(height: 12),
    TextButton(onPressed: _cancel, child: const Text('Batal')),
  ];

  List<Widget> _answerStage() {
    final answer = _answer!;
    final color = answer.listed ? AppColors.green : AppColors.orange;
    return [
      Text(
        '"$_asked"',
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
            Icon(answer.listed ? Icons.menu_book_rounded : Icons.local_pharmacy_rounded, color: color),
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
      Text(
        answer.listed
            ? 'Jawaban diambil dari etiket. Jangan mengubah dosis tanpa bertanya ke dokter.'
            : 'Untuk hal yang tidak tertulis di etiket, tanyakan ke apoteker atau dokter.',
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

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.textSoft))),
        ],
      ),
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
