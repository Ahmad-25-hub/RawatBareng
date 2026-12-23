import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_user.dart';
import '../../models/dose_log.dart';
import '../../models/health_record.dart';
import '../../models/voice_report.dart';
import '../../services/ai_service.dart';
import '../../services/dose_log_service.dart';
import '../../services/health_record_service.dart';
import '../../services/speech_service.dart';
import '../../services/voice_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/medication_widgets.dart';
import '../../widgets/scan_widgets.dart';
import '../health/record_form_screen.dart';
import 'dose_actions.dart';
import 'voice_answer_sheet.dart';

/// Hasil lembar lapor suara: baris yang disimpan, atau pasien memilih [manual].
class VoiceReportResult {
  const VoiceReportResult(this.items) : manual = false;
  const VoiceReportResult.manual() : items = const [], manual = true;

  final List<ReportItem> items;
  final bool manual;
}

/// AI-2 lapor bebas: pasien menceritakan obat, tensi, gula darah, dan keluhan
/// dalam satu kalimat, misalnya "udah minum paramex, tensi tadi pagi jam
/// delapan 132/80".
///
/// Hasilnya ditampilkan dalam satu ringkasan dan baru dicatat setelah pasien
/// menekan **Simpan** satu kali, karena pengenal suara bisa salah dengar angka.
/// [initialText] diisi jika kalimatnya sudah terdengar di lembar lain.
Future<void> showVoiceReportSheet(
  BuildContext context,
  AppUser patient, {
  String? initialText,
  SpeechInput? speech,
  AiService? ai,
}) async {
  // Pembacaan pengingat (D8) dihentikan supaya tidak ikut terekam.
  await voice.stop();
  if (!context.mounted) return;
  final result = await showModalBottomSheet<VoiceReportResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => VoiceReportSheet(
      patientId: patient.id,
      speech: speech ?? longSpeechInput,
      ai: ai ?? aiService,
      dosesOn: (day) => doseLogs.dosesOn(patient.id, day),
      initialText: initialText,
    ),
  );
  if (result == null || !context.mounted) return;
  if (result.manual) {
    openRecordForm(context, patient);
    return;
  }
  await applyVoiceReport(context, result.items);
}

/// Mencatat semua baris yang disetujui pasien: catatan kesehatan (D7) dan
/// dosis yang sudah diminum (D4, termasuk pengingat dan stok).
Future<void> applyVoiceReport(
  BuildContext context,
  List<ReportItem> items, {
  HealthRecordService? records,
  Future<void> Function(Dose dose)? recordDose,
}) async {
  var saved = 0;
  for (final item in items) {
    switch (item) {
      case RecordItem(:final record):
        await (records ?? healthRecords).save(record);
        saved++;
      case DoseItem(:final dose):
        if (item.alreadyTaken) continue;
        await (recordDose ?? (d) => recordDoseAnswer(d, DoseStatus.sudah))(dose);
        saved++;
    }
  }
  if (saved > 0 && context.mounted) {
    showMessage(context, '$saved catatan tersimpan. Keluarga bisa melihatnya 💜');
  }
}

enum _Stage { listening, typing, thinking, summary, unclear }

class VoiceReportSheet extends StatefulWidget {
  const VoiceReportSheet({
    super.key,
    required this.patientId,
    required this.speech,
    required this.ai,
    required this.dosesOn,
    this.initialText,
    this.clock = DateTime.now,
  });

  final String patientId;
  final SpeechInput speech;
  final AiService ai;

  /// Dosis pasien pada satu hari beserta statusnya.
  final List<Dose> Function(DateTime day) dosesOn;
  final String? initialText;
  final DateTime Function() clock;

  @override
  State<VoiceReportSheet> createState() => _VoiceReportSheetState();
}

class _VoiceReportSheetState extends State<VoiceReportSheet> {
  static const _example = 'Contoh: "udah minum amlodipin, tensi tadi pagi jam delapan 132/80, agak pusing".';

  /// Batas panjang laporan di Edge Function.
  static const _maxLength = 500;

  var _stage = _Stage.listening;
  var _heard = '';

  /// Pasien sudah menekan "Selesai bicara", kata terakhir sedang ditunggu.
  var _finishing = false;
  String? _message;

  /// True jika AI yang gagal, jadi kalimat yang sama bisa dikirim lagi tanpa
  /// diucapkan ulang.
  var _canResend = false;

  /// AI belum menjawab setelah 15 detik.
  var _slow = false;
  Timer? _slowTimer;

  var _items = <ReportItem>[];
  final _excluded = <int>{};
  var _notRecorded = const <String>[];
  final _typed = TextEditingController();

  /// Naik setiap kali mulai mendengar/menunggu AI, supaya hasil yang sudah
  /// tidak dipakai diabaikan.
  var _attempt = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final text = widget.initialText;
      text == null ? _listen() : _understand(text);
    });
  }

  @override
  void dispose() {
    _attempt++;
    _slowTimer?.cancel();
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
      _finishing = false;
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
        _showUnclear(error ?? 'Suara belum terdengar. Tekan "Bicara lagi" lalu bicara lebih dekat ke HP.');
      },
    );
    if (!ok && mounted && attempt == _attempt) {
      setState(() {
        _stage = _Stage.typing;
        _message = 'Pengenal suara tidak tersedia di HP ini. Ketik saja laporannya.';
      });
    }
  }

  Future<void> _understand(String text) async {
    final transcript = text.trim();
    final attempt = ++_attempt;
    if (transcript.isEmpty) {
      _showUnclear('Laporan belum terdengar. Coba ulangi.');
      return;
    }
    if (transcript.length > _maxLength) {
      // Jangan dipotong diam-diam: bagian akhirnya bisa berisi angka penting.
      setState(() {
        _heard = transcript;
        _typed.text = transcript;
        _message = 'Laporannya terlalu panjang. Hapus bagian yang tidak perlu dulu, lalu tekan Lanjut.';
        _stage = _Stage.typing;
      });
      return;
    }

    _slowTimer?.cancel();
    _slowTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && attempt == _attempt) setState(() => _slow = true);
    });
    setState(() {
      _heard = transcript;
      _slow = false;
      _stage = _Stage.thinking;
    });
    try {
      final now = widget.clock();
      final report = await widget.ai.understandReport(
        transcript,
        scheduledMedicines: [for (final dose in widget.dosesOn(now)) dose.schedule.displayName],
        now: now,
      );
      if (!mounted || attempt != _attempt) return;
      final items = buildReportItems(
        report,
        patientId: widget.patientId,
        now: widget.clock(),
        dosesOn: widget.dosesOn,
      );
      if (items.isEmpty) {
        _showUnclear(
          [
            'Belum ada yang bisa dicatat dari kalimat ini.',
            if (report.notRecorded.isNotEmpty) '${report.notRecorded.join('. ')}.',
            'Sebutkan obat yang sudah diminum, angka tensi atau gula darah, atau keluhan.',
          ].join(' '),
        );
        return;
      }
      setState(() {
        _items = items;
        _excluded.clear();
        _notRecorded = report.notRecorded;
        _stage = _Stage.summary;
      });
    } on AiException catch (error) {
      if (!mounted || attempt != _attempt) return;
      _showUnclear(error.message, canResend: true);
    } finally {
      if (attempt == _attempt) _slowTimer?.cancel();
    }
  }

  void _showUnclear(String message, {bool canResend = false}) => setState(() {
    _stage = _Stage.unclear;
    _message = message;
    _canResend = canResend;
  });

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

  void _finish(VoiceReportResult? result) {
    _attempt++;
    widget.speech.cancel();
    Navigator.pop(context, result);
  }

  Future<void> _edit(int index) async {
    final item = _items[index] as RecordItem;
    final record = await showDialog<HealthRecord>(
      context: context,
      builder: (_) => _EditMeasurementDialog(record: item.record, now: widget.clock()),
    );
    // Yang sudah diperiksa pasien tidak perlu ditandai kuning lagi.
    if (record != null && mounted) setState(() => _items[index] = RecordItem(record));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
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
                    const Expanded(
                      child: Text('Lapor dengan suara', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => _finish(null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...switch (_stage) {
                  _Stage.listening => _listeningContent(),
                  _Stage.typing => _typingContent(),
                  _Stage.thinking => _thinkingContent(),
                  _Stage.unclear => _unclearContent(),
                  _Stage.summary => _summaryContent(),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget get _manualButton => TextButton(
    key: const Key('voice-report-manual'),
    onPressed: () => _finish(const VoiceReportResult.manual()),
    child: const Text('Isi manual'),
  );

  List<Widget> _listeningContent() => [
    const MicBadge(active: true),
    const SizedBox(height: 14),
    if (_heard.isEmpty)
      const Text(
        'Mendengarkan…',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      )
    else
      // Teks panjang digulung ke kata terakhir, supaya tombol tetap terlihat.
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 160),
        child: SingleChildScrollView(reverse: true, child: HeardText(_heard)),
      ),
    const SizedBox(height: 6),
    Text(
      _finishing
          ? 'Sebentar, menunggu kata terakhir…'
          : _heard.isEmpty
          ? _example
          : 'Masih mendengarkan. Boleh berhenti sejenak, tekan tombol kalau sudah selesai.',
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.textSoft),
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      key: const Key('voice-report-stop'),
      onPressed: _finishing
          ? null
          : () {
              setState(() => _finishing = true);
              widget.speech.stop();
            },
      icon: const Icon(Icons.stop_rounded),
      label: const Text('Selesai bicara'),
    ),
    TextButton(onPressed: _startTyping, child: const Text('Ketik saja')),
  ];

  List<Widget> _typingContent() => [
    if (_message != null) ...[
      InfoNote(icon: Icons.info_outline_rounded, text: _message!),
      const SizedBox(height: 14),
    ],
    TextField(
      key: const Key('voice-report-field'),
      controller: _typed,
      autofocus: true,
      minLines: 2,
      maxLines: 4,
      maxLength: _maxLength,
      // Kelebihan huruf ditandai merah, bukan dipotong dari belakang.
      maxLengthEnforcement: MaxLengthEnforcement.none,
      decoration: const InputDecoration(hintText: 'Contoh: udah minum amlodipin, tensi jam 08.00 132/80'),
    ),
    FilledButton.icon(
      key: const Key('voice-report-send'),
      onPressed: () => _understand(_typed.text),
      icon: const Icon(Icons.send_rounded),
      label: const Text('Lanjut'),
    ),
    TextButton.icon(onPressed: _listen, icon: const Icon(Icons.mic_rounded), label: const Text('Bicara saja')),
  ];

  List<Widget> _thinkingContent() => [
    HeardText(_heard),
    const SizedBox(height: 18),
    const Center(child: CircularProgressIndicator()),
    const SizedBox(height: 14),
    Text(
      _slow ? 'AI sedang ramai, masih mencoba…' : 'Menyusun laporan…',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 4),
    const Text(
      'Biasanya beberapa detik.',
      textAlign: TextAlign.center,
      style: TextStyle(color: AppColors.textSoft),
    ),
    const SizedBox(height: 8),
    _manualButton,
  ];

  List<Widget> _unclearContent() => [
    const MicBadge(active: false),
    if (_heard.isNotEmpty) ...[const SizedBox(height: 14), HeardText(_heard)],
    const SizedBox(height: 12),
    Text(
      _message ?? '',
      key: const Key('voice-report-message'),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 15.5, height: 1.4),
    ),
    const SizedBox(height: 14),
    if (_canResend) ...[
      FilledButton.icon(
        key: const Key('voice-report-resend'),
        onPressed: () => _understand(_heard),
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Coba lagi'),
      ),
      const SizedBox(height: 10),
    ],
    OutlinedButton.icon(onPressed: _listen, icon: const Icon(Icons.mic_rounded), label: const Text('Bicara lagi')),
    const SizedBox(height: 10),
    OutlinedButton.icon(
      onPressed: _startTyping,
      icon: const Icon(Icons.keyboard_rounded),
      label: const Text('Ketik'),
    ),
    _manualButton,
  ];

  List<Widget> _summaryContent() {
    bool saveable(ReportItem item) => item is! DoseItem || !item.alreadyTaken;
    final all = [
      for (final (index, item) in _items.indexed)
        if (saveable(item)) index,
    ];
    final selected = all.where((index) => !_excluded.contains(index)).toList();
    final offSchedule = [
      for (final item in _items)
        if (item is RecordItem) ?item.offScheduleMedicine,
    ];

    return [
      HeardText(_heard),
      const SizedBox(height: 16),
      const Text('Yang akan dicatat', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      for (final (index, item) in _items.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NeedsCheck(
            id: 'report-$index',
            active: item.checkHint != null,
            hint: item.checkHint ?? '',
            child: _ReportRow(
              item: item,
              selected: selected.contains(index),
              onChanged: saveable(item)
                  ? (value) => setState(() => value ? _excluded.remove(index) : _excluded.add(index))
                  : null,
              onEdit: item is RecordItem && item.record.type != RecordType.keluhan ? () => _edit(index) : null,
            ),
          ),
        ),
      if (offSchedule.isNotEmpty) ...[
        InfoNote(
          icon: Icons.local_pharmacy_rounded,
          text:
              '${offSchedule.join(', ')} tidak ada di jadwal obat hari ini. Tanyakan ke apoteker atau dokter '
              'apakah aman diminum bersama obat rutin Anda.',
        ),
        const SizedBox(height: 10),
      ],
      if (_notRecorded.isNotEmpty) ...[
        InfoNote(icon: Icons.info_outline_rounded, text: 'Tidak dicatat: ${_notRecorded.join('; ')}.'),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 4),
      if (all.isEmpty)
        FilledButton(onPressed: () => _finish(null), child: const Text('Tutup'))
      else
        FilledButton.icon(
          key: const Key('voice-report-save'),
          onPressed: selected.isEmpty
              ? null
              : () => _finish(VoiceReportResult([for (final index in selected) _items[index]])),
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          icon: const Icon(Icons.check_rounded),
          label: Text(
            selected.length == all.length
                ? (all.length == 1 ? 'Simpan' : 'Simpan semua')
                : 'Simpan ${selected.length} catatan',
          ),
        ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton.icon(onPressed: _listen, icon: const Icon(Icons.mic_rounded), label: const Text('Ulangi')),
          TextButton.icon(
            onPressed: _startTyping,
            icon: const Icon(Icons.keyboard_rounded),
            label: const Text('Ubah kalimat'),
          ),
        ],
      ),
    ];
  }
}

/// Satu baris ringkasan: centang, isi catatan, dan tombol ubah untuk angka.
class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.item, required this.selected, this.onChanged, this.onEdit});

  final ReportItem item;
  final bool selected;

  /// Null jika baris ini tidak perlu disimpan (dosis sudah tercatat).
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final (icon, color, title, detail) = switch (item) {
      DoseItem(:final dose, :final alreadyTaken) => (
        Icons.medication_rounded,
        medicineColor(dose.schedule.medicineId),
        dose.schedule.displayName,
        alreadyTaken
            ? 'Dosis pukul ${dose.time} sudah tercatat sebelumnya'
            : 'Sudah diminum · dosis ${dayLabel(dose.scheduled.time).toLowerCase()} pukul ${dose.time}',
      ),
      RecordItem(:final record, :final offScheduleMedicine) => (
        offScheduleMedicine != null ? Icons.medication_liquid_rounded : recordStyle(record.type).$1,
        recordStyle(record.type).$2,
        switch (record.type) {
          RecordType.tensi => 'Tensi ${record.valueText} ${record.unit}',
          RecordType.gulaDarah => '${record.note.isEmpty ? 'Gula darah' : record.note} ${record.valueText} ${record.unit}',
          RecordType.keluhan => offScheduleMedicine != null ? record.note : 'Keluhan: ${record.note}',
        },
        '${dayLabel(record.time)}, ${formatTime(record.time)}',
      ),
    };

    return Material(
      color: selected ? color.withValues(alpha: 0.08) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? color.withValues(alpha: 0.4) : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!selected),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(detail, style: const TextStyle(color: AppColors.textSoft, fontSize: 13.5)),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: 'Ubah angka atau jam',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded, size: 20),
                ),
              if (onChanged != null)
                Checkbox(value: selected, onChanged: (value) => onChanged(value ?? false))
              else
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.check_circle_rounded, color: AppColors.green),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Memperbaiki angka atau jam yang salah dengar tanpa mengulang laporan.
class _EditMeasurementDialog extends StatefulWidget {
  const _EditMeasurementDialog({required this.record, required this.now});

  final HealthRecord record;
  final DateTime now;

  @override
  State<_EditMeasurementDialog> createState() => _EditMeasurementDialogState();
}

class _EditMeasurementDialogState extends State<_EditMeasurementDialog> {
  late final _first = TextEditingController(text: '${widget.record.systolic ?? widget.record.sugar}');
  late final _second = TextEditingController(text: '${widget.record.diastolic ?? ''}');
  late DateTime _time = widget.record.time;
  String? _error;

  bool get _isPressure => widget.record.type == RecordType.tensi;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_time),
      helpText: 'Jam pengukuran',
    );
    if (clock == null || !mounted) return;
    setState(() => _time = DateTime(_time.year, _time.month, _time.day, clock.hour, clock.minute));
  }

  void _save() {
    final first = int.tryParse(_first.text);
    final second = int.tryParse(_second.text);
    final error = _isPressure ? bloodPressureError(first, second) : sugarError(first);
    if (error != null || _time.isAfter(widget.now)) {
      setState(() => _error = error ?? 'Jam ini belum tiba. Pilih jam yang sudah lewat.');
      return;
    }
    final record = widget.record;
    Navigator.pop(
      context,
      HealthRecord(
        id: record.id,
        patientId: record.patientId,
        type: record.type,
        time: _time,
        systolic: _isPressure ? first : null,
        diastolic: _isPressure ? second : null,
        sugar: _isPressure ? null : first,
        note: record.note,
      ),
    );
  }

  Widget _number(String key, TextEditingController controller, String label) => TextField(
    key: Key(key),
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: 3,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
    decoration: InputDecoration(helperText: label, counterText: ''),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isPressure ? 'Ubah tensi' : 'Ubah gula darah'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isPressure)
              Row(
                children: [
                  Expanded(child: _number('edit-first', _first, 'Atas')),
                  const SizedBox(width: 12),
                  Expanded(child: _number('edit-second', _second, 'Bawah')),
                ],
              )
            else
              _number('edit-first', _first, 'mg/dL'),
            const SizedBox(height: 14),
            PickerField(
              icon: Icons.schedule_rounded,
              text: '${dayLabel(_time)}, ${formatTime(_time)}',
              onTap: _pickTime,
            ),
            if (_error != null) ErrorBox(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        TextButton(key: const Key('edit-save'), onPressed: _save, child: const Text('Pakai')),
      ],
    );
  }
}

/// Kartu di beranda pasien untuk membuka lapor suara.
class VoiceReportCard extends StatelessWidget {
  const VoiceReportCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('voice-report-button'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: const Row(
        children: [
          SoftIcon(Icons.mic_rounded, color: AppColors.primary),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Lapor dengan suara', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                SizedBox(height: 2),
                Text(
                  '"Udah minum obat, tensi tadi pagi 132/80"',
                  style: TextStyle(color: AppColors.textSoft, fontSize: 13.5),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.textSoft),
        ],
      ),
    );
  }
}
