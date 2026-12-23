import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/control_visit.dart';
import '../../models/doctor_report.dart';
import '../../services/doctor_report_pdf.dart';
import '../../services/doctor_report_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import 'doctor_report_page.dart';

/// Kartu "Laporan untuk dokter" (AI-4) di halaman jadwal kontrol.
///
/// Mulai H-3 laporan disiapkan otomatis; sebelumnya bisa disiapkan manual.
/// Pasien dan keluarga bisa menambahkan pertanyaan untuk dokter.
class DoctorReportCard extends StatefulWidget {
  const DoctorReportCard({
    super.key,
    required this.patient,
    required this.visit,
    this.service,
    this.sharer = sharePdfFile,
  });

  final AppUser patient;
  final ControlVisit visit;
  final DoctorReportService? service;
  final PdfSharer sharer;

  @override
  State<DoctorReportCard> createState() => _DoctorReportCardState();
}

class _DoctorReportCardState extends State<DoctorReportCard> {
  DoctorReportService get _service => widget.service ?? doctorReports;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(DoctorReportCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visit.id != widget.visit.id) _start();
  }

  void _start() {
    unawaited(_service.loadQuestions(widget.visit.id));
    if (_service.isDue(widget.visit)) unawaited(_service.ensure(widget.visit));
  }

  void _open(DoctorReport report) => openDoctorReport(
    context,
    patient: widget.patient,
    visit: widget.visit,
    report: report,
    service: _service,
    sharer: widget.sharer,
  );

  Future<void> _addQuestion() async {
    final text = await showDialog<String>(context: context, builder: (_) => const _QuestionDialog());
    if (text == null || !mounted) return;
    final failed = await _service.addQuestion(widget.visit, text);
    if (!mounted) return;
    showMessage(context, failed ?? 'Pertanyaan disimpan.');
  }

  Future<void> _removeQuestion(DoctorQuestion question) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus pertanyaan?',
      message: question.text,
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    final failed = await _service.removeQuestion(question);
    if (failed != null && mounted) showMessage(context, failed);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final visit = widget.visit;
        final state = _service.stateOf(visit.id);
        if (state == null && _service.isDue(visit)) {
          // Misalnya hari berganti saat halaman terbuka, atau akun baru masuk.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_service.ensure(visit));
          });
        }
        final questions = _service.questionsOf(visit.id);
        final report = state?.report;

        return AppCard(
          key: const Key('doctor-report-card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  SoftIcon(Icons.description_rounded, color: AppColors.primary, size: 44),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Laporan untuk dokter', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(
                          'Kepatuhan, tensi, gula darah, keluhan, dan pertanyaan',
                          style: TextStyle(color: AppColors.textSoft, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _status(state),
              const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1)),
              Text(
                questions.isEmpty ? 'Pertanyaan untuk dokter' : 'Pertanyaan untuk dokter (${questions.length})',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              if (questions.isEmpty)
                const Text(
                  'Tulis hal yang ingin ditanyakan saat kontrol. Keluarga juga bisa menambahkan.',
                  style: TextStyle(color: AppColors.textSoft),
                ),
              for (final question in questions)
                _QuestionTile(
                  question: question,
                  isExtra: report != null && !report.questionIds.contains(question.id),
                  onDelete: _service.canDelete(question) ? () => _removeQuestion(question) : null,
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('doctor-question-add'),
                onPressed: _addQuestion,
                icon: const Icon(Icons.add_comment_rounded),
                label: const Text('Tambah pertanyaan'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _status(ReportState? state) {
    final visit = widget.visit;
    if (state == null) {
      if (_service.isDue(visit)) return const _Working('Memeriksa laporan…');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Disiapkan otomatis mulai ${formatShortDate(_service.prepareDateOf(visit))} (H-3) '
            'dari catatan sejak kontrol terakhir.',
            style: const TextStyle(color: AppColors.textSoft),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('doctor-report-prepare'),
              onPressed: () => _service.ensure(visit),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('Siapkan sekarang'),
            ),
          ),
        ],
      );
    }

    switch (state.status) {
      case ReportStatus.checking:
        return const _Working('Memeriksa laporan…');
      case ReportStatus.generating:
        return const _Working('AI sedang menyusun laporan. Biasanya beberapa detik.');
      case ReportStatus.noData:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Belum ada catatan minum obat, tensi, gula darah, keluhan, atau pertanyaan '
              'sejak kontrol terakhir.',
              style: TextStyle(color: AppColors.textSoft),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => _service.retry(visit), child: const Text('Periksa lagi')),
            ),
          ],
        );
      case ReportStatus.failed:
        final fallback = state.fallback;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              state.error ?? 'Laporan belum bisa dibuat.',
              key: const Key('doctor-report-error'),
              style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(onPressed: () => _service.retry(visit), child: const Text('Coba lagi')),
                ),
                if (fallback != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('doctor-report-fallback'),
                      onPressed: () => _open(fallback),
                      child: const FittedBox(child: Text('Lihat tanpa AI')),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      case ReportStatus.ready:
        final report = state.report!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Laporan siap · catatan ${report.period.label}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (_service.isUpdating(visit.id)) const _Working('Memperbarui dengan catatan terbaru…'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('doctor-report-open'),
                    onPressed: () => _open(report),
                    child: const Text('Lihat'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => shareDoctorReport(
                      context,
                      report: report,
                      patient: widget.patient,
                      visit: visit,
                      extraQuestions: report.extraQuestions(_service.questionsOf(visit.id)),
                      sharer: widget.sharer,
                    ),
                    child: const FittedBox(child: Text('Bagikan PDF')),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile({required this.question, required this.isExtra, this.onDelete});

  final DoctorQuestion question;

  /// Ditambahkan setelah laporan dibuat.
  final bool isExtra;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.help_outline_rounded, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(question.text),
                if (question.fromFamily || isExtra)
                  Text(
                    [
                      if (question.fromFamily) 'dari keluarga',
                      if (isExtra) 'ditambahkan setelah laporan dibuat',
                    ].join(' · '),
                    style: const TextStyle(color: AppColors.textSoft, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              tooltip: 'Hapus pertanyaan',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textSoft),
            ),
        ],
      ),
    );
  }
}

class _QuestionDialog extends StatefulWidget {
  const _QuestionDialog();

  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pertanyaan untuk dokter', style: TextStyle(fontWeight: FontWeight.w800)),
      content: TextField(
        key: const Key('doctor-question-field'),
        controller: _text,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        maxLength: DoctorQuestion.maxLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Contoh: Apakah pusing pagi hari ada hubungannya dengan obat?'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        TextButton(
          key: const Key('doctor-question-save'),
          onPressed: () => Navigator.pop(context, _text.text),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _Working extends StatelessWidget {
  const _Working(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.textSoft))),
        ],
      ),
    );
  }
}
