import 'package:flutter/material.dart';

import '../../models/dose_log.dart';
import '../../models/health_record.dart';
import '../../models/voice_answer.dart';
import '../../services/account_service.dart';
import '../../services/ai_service.dart';
import '../../services/health_record_service.dart';
import '../../services/speech_service.dart';
import '../../services/voice_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/medication_widgets.dart';
import 'dose_actions.dart';
import 'voice_report_sheet.dart';

/// Pilihan pasien dari lembar jawab suara.
class VoiceAction {
  const VoiceAction({this.status, this.complaint, this.confirmed = false, this.report});

  /// Jawaban untuk dosis, atau null jika hanya mencatat keluhan.
  final DoseStatus? status;

  /// Keluhan yang dicatat ke catatan kesehatan (D7).
  final String? complaint;

  /// True jika pasien sudah mengonfirmasi di lembar ini, jadi "Lewati" tidak
  /// perlu ditanyakan lagi.
  final bool confirmed;

  /// Kalimat yang juga menyebut angka tensi atau gula darah. Lembar ini hanya
  /// menjawab satu dosis, jadi kalimatnya diteruskan ke lapor bebas.
  final String? report;
}

/// AI-2 Lapor suara: pasien menjawab pengingat dengan suara.
///
/// Alurnya sesuai dokumen konsep:
/// - "Sudah" → tercatat, stok berkurang.
/// - "Nanti habis makan" → pengingat diulang 30 menit lagi.
/// - "Pusing, jadi belum" → dicatat sebagai keluhan dan dosis ditunda.
///
/// Jawaban sederhana dicocokkan dengan kata kunci di HP; hanya kalimat yang
/// tidak jelas dikirim ke AI. Hasilnya selalu ditampilkan dulu dan baru
/// dicatat setelah pasien menekan tombol. Tombol Sudah/Tunda/Lewati biasa
/// selalu ada, jadi pasien tetap bisa menjawab walau AI gagal atau lambat.
Future<void> showVoiceAnswerSheet(
  BuildContext context,
  Dose dose, {
  SpeechInput? speech,
  AiService? ai,
}) async {
  // Pembacaan pengingat (D8) dihentikan supaya tidak ikut terekam.
  await voice.stop();
  if (!context.mounted) return;
  final action = await showModalBottomSheet<VoiceAction>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => VoiceAnswerSheet(dose: dose, speech: speech ?? speechInput, ai: ai ?? aiService),
  );
  if (action == null || !context.mounted) return;
  final report = action.report;
  final patient = accounts.currentUser;
  if (report != null && patient != null) {
    await showVoiceReportSheet(context, patient, initialText: report, speech: speech, ai: ai);
    return;
  }
  await applyVoiceAction(context, dose, action);
}

/// Mencatat pilihan pasien: keluhan ke catatan kesehatan (D7), lalu jawaban
/// dosis lewat alur catat minum yang sama dengan tombol biasa (D4).
Future<void> applyVoiceAction(
  BuildContext context,
  Dose dose,
  VoiceAction action, {
  HealthRecordService? records,
}) async {
  final complaint = action.complaint?.trim();
  if (complaint != null && complaint.isNotEmpty) {
    await (records ?? healthRecords).save(
      HealthRecord(
        id: newId(),
        patientId: dose.schedule.patientId,
        type: RecordType.keluhan,
        time: DateTime.now(),
        note: complaint.length > 200 ? complaint.substring(0, 200) : complaint,
      ),
    );
  }
  if (!context.mounted) return;
  final status = action.status;
  if (status == null) {
    if (complaint != null) showMessage(context, 'Keluhan dicatat. Keluarga bisa melihatnya.');
    return;
  }
  await answerDose(
    context,
    dose,
    status,
    confirmSkip: !action.confirmed,
    messagePrefix: complaint != null ? 'Keluhan dicatat. ' : '',
  );
}

enum _Stage { listening, typing, thinking, understood, unclear }

class VoiceAnswerSheet extends StatefulWidget {
  const VoiceAnswerSheet({super.key, required this.dose, required this.speech, required this.ai});

  final Dose dose;
  final SpeechInput speech;
  final AiService ai;

  @override
  State<VoiceAnswerSheet> createState() => _VoiceAnswerSheetState();
}

class _VoiceAnswerSheetState extends State<VoiceAnswerSheet> {
  var _stage = _Stage.listening;
  var _heard = '';
  VoiceAnswer? _answer;
  String? _message;
  final _typed = TextEditingController();

  /// Naik setiap kali mulai mendengar/menunggu AI, supaya hasil yang sudah
  /// tidak dipakai (misalnya pasien menekan "Ulangi") diabaikan.
  var _attempt = 0;

  Dose get dose => widget.dose;

  /// Tombol Tunda hanya ada setelah jam minum tiba, sama seperti tombol biasa,
  /// supaya pengingat jam aslinya tidak ikut terhapus.
  bool get _canPostpone => dose.status.isOpen && dose.isDue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  @override
  void dispose() {
    _attempt++;
    widget.speech.cancel();
    _typed.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    final attempt = ++_attempt;
    await widget.speech.cancel();
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _stage = _Stage.listening;
      _heard = '';
      _answer = null;
      _message = null;
    });
    final ok = await widget.speech.start(
      onText: (text, isFinal) {
        if (!mounted || attempt != _attempt) return;
        if (isFinal) {
          _understand(text);
        } else {
          setState(() => _heard = text);
        }
      },
      onEnd: (error) {
        if (!mounted || attempt != _attempt || _stage != _Stage.listening) return;
        setState(() {
          _stage = _Stage.unclear;
          _message = error ?? 'Suara belum terdengar. Tekan "Ulangi" lalu bicara lebih dekat ke HP.';
        });
      },
    );
    if (!ok && mounted && attempt == _attempt) {
      setState(() {
        _stage = _Stage.typing;
        _message = 'Pengenal suara tidak tersedia di HP ini. Ketik jawabannya, atau tekan tombol di bawah.';
      });
    }
  }

  Future<void> _understand(String text) async {
    final transcript = text.trim();
    final attempt = ++_attempt;
    if (transcript.isEmpty) {
      setState(() {
        _stage = _Stage.unclear;
        _message = 'Jawaban belum terdengar. Coba ulangi.';
      });
      return;
    }

    // "Sudah, tensi saya 132/80" berisi lebih dari jawaban satu dosis.
    if (mentionsMeasurement(transcript)) {
      _finish(VoiceAction(report: transcript));
      return;
    }

    // Jawaban sederhana dipahami langsung di HP tanpa memakai kuota AI.
    final local = matchVoiceKeywords(transcript);
    if (local != null) {
      setState(() {
        _heard = transcript;
        _answer = local;
        _stage = _Stage.understood;
      });
      return;
    }

    setState(() {
      _heard = transcript;
      _stage = _Stage.thinking;
    });
    try {
      final answer = await widget.ai.understandVoice(transcript, medicine: dose.schedule.displayName);
      if (!mounted || attempt != _attempt) return;
      setState(() {
        if (answer.intent == VoiceIntent.tidakJelas) {
          _stage = _Stage.unclear;
          _message = 'Maaf, maksud jawabannya belum jelas. Coba ucapkan "sudah", "nanti", atau sebutkan keluhannya.';
        } else {
          _answer = answer;
          _stage = _Stage.understood;
        }
      });
    } on AiException catch (error) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _stage = _Stage.unclear;
        _message = '${error.message} Tekan tombol di bawah untuk menjawab.';
      });
    }
  }

  Future<void> _startTyping() async {
    _attempt++;
    await widget.speech.cancel();
    if (!mounted) return;
    setState(() {
      _stage = _Stage.typing;
      _message = null;
      _typed.text = _heard;
    });
  }

  void _finish(VoiceAction? action) {
    _attempt++;
    widget.speech.cancel();
    Navigator.pop(context, action);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SoftIcon(Icons.medication_rounded, color: medicineColor(dose.schedule.medicineId), size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Jawab dengan suara', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                          Text(
                            '${dose.schedule.displayName} · ${dose.time}',
                            style: const TextStyle(color: AppColors.textSoft),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => _finish(null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ..._stageContent(),
                const SizedBox(height: 18),
                _ManualButtons(
                  title: _stage == _Stage.understood ? 'Bukan itu? Pilih sendiri' : 'Atau tekan tombol',
                  canPostpone: _canPostpone,
                  onAnswer: (status) => _finish(VoiceAction(status: status)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _stageContent() {
    switch (_stage) {
      case _Stage.listening:
        return [
          const MicBadge(active: true),
          const SizedBox(height: 14),
          Text(
            _heard.isEmpty ? 'Mendengarkan…' : '“$_heard”',
            key: const Key('voice-heard'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Contoh: "sudah", "nanti habis makan", atau "pusing, jadi belum".',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSoft),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: widget.speech.stop,
            icon: const Icon(Icons.stop_rounded),
            label: const Text('Selesai bicara'),
          ),
          TextButton(onPressed: _startTyping, child: const Text('Ketik jawaban')),
        ];

      case _Stage.typing:
        return [
          if (_message != null) ...[
            InfoNote(icon: Icons.mic_off_rounded, text: _message!),
            const SizedBox(height: 14),
          ],
          TextField(
            key: const Key('voice-typed-field'),
            controller: _typed,
            autofocus: true,
            maxLength: 300,
            textInputAction: TextInputAction.send,
            onSubmitted: _understand,
            decoration: const InputDecoration(hintText: 'Contoh: belum, nanti habis makan'),
          ),
          FilledButton.icon(
            key: const Key('voice-send-button'),
            onPressed: () => _understand(_typed.text),
            icon: const Icon(Icons.send_rounded),
            label: const Text('Kirim jawaban'),
          ),
          TextButton.icon(
            onPressed: _listen,
            icon: const Icon(Icons.mic_rounded),
            label: const Text('Bicara saja'),
          ),
        ];

      case _Stage.thinking:
        return [
          HeardText(_heard),
          const SizedBox(height: 18),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 14),
          const Text(
            'Memahami jawaban…',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'AI butuh beberapa detik. Sambil menunggu, Anda bisa menekan tombol di bawah.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSoft),
          ),
          TextButton.icon(onPressed: _listen, icon: const Icon(Icons.refresh_rounded), label: const Text('Ulangi')),
        ];

      case _Stage.unclear:
        return [
          const MicBadge(active: false),
          if (_heard.isNotEmpty) ...[const SizedBox(height: 14), HeardText(_heard)],
          const SizedBox(height: 12),
          Text(
            _message ?? '',
            key: const Key('voice-message'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _listen,
                  icon: const Icon(Icons.mic_rounded),
                  label: const Text('Ulangi'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _startTyping,
                  icon: const Icon(Icons.keyboard_rounded),
                  label: const Text('Ketik'),
                ),
              ),
            ],
          ),
        ];

      case _Stage.understood:
        return _understoodContent(_answer!);
    }
  }

  List<Widget> _understoodContent(VoiceAnswer answer) {
    final schedule = dose.schedule;
    final (icon, color) = switch (answer.intent) {
      VoiceIntent.sudah => (Icons.check_circle_rounded, AppColors.green),
      VoiceIntent.tunda => (Icons.snooze_rounded, AppColors.orange),
      VoiceIntent.lewati => (Icons.remove_circle_rounded, AppColors.red),
      VoiceIntent.keluhan => (Icons.sick_rounded, AppColors.blue),
      VoiceIntent.tidakJelas => (Icons.help_rounded, AppColors.textSoft),
    };

    final header = <Widget>[
      HeardText(answer.transcript),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    answer.intent.label,
                    key: const Key('voice-intent'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
                  ),
                  Text(
                    switch (answer.intent) {
                      VoiceIntent.sudah => '${schedule.doseLabel} dicatat sudah diminum.',
                      VoiceIntent.tunda when _canPostpone => 'Diingatkan lagi 30 menit lagi.',
                      VoiceIntent.tunda => 'Belum waktunya minum. Pengingat tetap berbunyi pukul ${dose.time}.',
                      VoiceIntent.lewati => 'Dosis pukul ${dose.time} dicatat tidak diminum.',
                      VoiceIntent.keluhan => answer.complaint ?? '',
                      VoiceIntent.tidakJelas => '',
                    },
                    style: const TextStyle(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ];

    final retry = TextButton.icon(
      onPressed: _listen,
      icon: const Icon(Icons.mic_rounded),
      label: const Text('Bukan, ulangi'),
    );

    switch (answer.intent) {
      case VoiceIntent.sudah:
        return [
          ...header,
          FilledButton.icon(
            key: const Key('voice-confirm'),
            onPressed: () => _finish(const VoiceAction(status: DoseStatus.sudah, confirmed: true)),
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Ya, catat sudah minum'),
          ),
          retry,
        ];
      case VoiceIntent.tunda:
        return [
          ...header,
          FilledButton.icon(
            key: const Key('voice-confirm'),
            onPressed: () => _finish(
              _canPostpone ? const VoiceAction(status: DoseStatus.ditunda, confirmed: true) : null,
            ),
            icon: Icon(_canPostpone ? Icons.snooze_rounded : Icons.check_rounded),
            label: Text(_canPostpone ? 'Ya, tunda 30 menit' : 'Mengerti'),
          ),
          retry,
        ];
      case VoiceIntent.lewati:
        return [
          ...header,
          FilledButton.icon(
            key: const Key('voice-confirm'),
            onPressed: () => _finish(const VoiceAction(status: DoseStatus.dilewati, confirmed: true)),
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            icon: const Icon(Icons.remove_circle_outline_rounded),
            label: const Text('Ya, lewati dosis ini'),
          ),
          retry,
        ];
      case VoiceIntent.keluhan:
        final complaint = answer.complaint ?? answer.transcript;
        final taken = mentionsTaken(answer.transcript);
        // Pilihan utama: "sudah, tapi mual" → sudah minum; "pusing, jadi
        // belum" → ditunda (dokumen konsep). Sebelum jamnya tiba, dosis
        // tidak bisa ditunda, jadi keluhannya saja yang dicatat.
        final withTaken = (
          'Catat keluhan · sudah minum',
          VoiceAction(status: DoseStatus.sudah, complaint: complaint, confirmed: true),
        );
        final withPostpone = (
          'Catat keluhan · tunda 30 menit',
          VoiceAction(status: DoseStatus.ditunda, complaint: complaint, confirmed: true),
        );
        final onlyComplaint = ('Catat keluhannya saja', VoiceAction(complaint: complaint, confirmed: true));
        final choices = taken
            ? [withTaken, if (_canPostpone) withPostpone, onlyComplaint]
            : _canPostpone
            ? [withPostpone, withTaken, onlyComplaint]
            : [onlyComplaint, withTaken];
        return [
          ...header,
          const InfoNote(
            icon: Icons.local_hospital_rounded,
            text: 'Kalau keluhan terasa berat, segera hubungi dokter atau keluarga.',
          ),
          const SizedBox(height: 14),
          for (final (index, (label, action)) in choices.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: index == 0
                  ? FilledButton(
                      key: const Key('voice-confirm'),
                      onPressed: () => _finish(action),
                      child: Text(label),
                    )
                  : OutlinedButton(onPressed: () => _finish(action), child: Text(label)),
            ),
          retry,
        ];
      case VoiceIntent.tidakJelas:
        return [...header, retry];
    }
  }
}

/// Kalimat yang terdengar, ditulis apa adanya.
class HeardText extends StatelessWidget {
  const HeardText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      '“$text”',
      key: const Key('voice-heard'),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic),
    );
  }
}

class MicBadge extends StatelessWidget {
  const MicBadge({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: active ? AppColors.primaryGradient : null,
          color: active ? null : AppColors.primarySoft,
          boxShadow: active
              ? const [BoxShadow(color: Color(0x557C5CFC), blurRadius: 24, offset: Offset(0, 8))]
              : null,
        ),
        child: Icon(
          active ? Icons.mic_rounded : Icons.mic_none_rounded,
          color: active ? Colors.white : AppColors.primary,
          size: 40,
        ),
      ),
    );
  }
}

/// Tombol biasa yang selalu ada, supaya pasien tetap bisa menjawab walau
/// suara tidak dikenali atau AI gagal.
class _ManualButtons extends StatelessWidget {
  const _ManualButtons({required this.title, required this.canPostpone, required this.onAnswer});

  final String title;
  final bool canPostpone;
  final ValueChanged<DoseStatus> onAnswer;

  /// Tiga tombol sejajar: padding kecil dan teks mengecil bila perlu, supaya
  /// kata tidak terpotong di HP kecil atau saat huruf diperbesar.
  Widget _manual(String label, DoseStatus status, Color? color) => OutlinedButton(
    onPressed: () => onAnswer(status),
    style: OutlinedButton.styleFrom(foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 6)),
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            // Flexible supaya judul tidak meluap saat huruf diperbesar (mode lansia).
            Flexible(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _manual('Sudah', DoseStatus.sudah, AppColors.green)),
            if (canPostpone) ...[
              const SizedBox(width: 8),
              Expanded(child: _manual('Tunda', DoseStatus.ditunda, null)),
            ],
            const SizedBox(width: 8),
            Expanded(child: _manual('Lewati', DoseStatus.dilewati, AppColors.red)),
          ],
        ),
      ],
    );
  }
}
