import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/control_visit.dart';
import '../../models/doctor_report.dart';
import '../../services/doctor_report_pdf.dart';
import '../../services/doctor_report_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';

/// Membuat PDF laporan lalu membuka menu bagikan HP.
Future<void> shareDoctorReport(
  BuildContext context, {
  required DoctorReport report,
  required AppUser patient,
  required ControlVisit visit,
  List<DoctorQuestion> extraQuestions = const [],
  PdfSharer sharer = sharePdfFile,
}) async {
  try {
    final bytes = await buildDoctorReportPdf(
      report: report,
      patientName: patient.name,
      visit: visit,
      extraQuestions: extraQuestions,
    );
    await sharer(bytes, doctorReportFilename(visit));
  } catch (error) {
    debugPrint('PDF laporan dokter gagal: $error');
    if (context.mounted) showMessage(context, 'PDF belum bisa dibuat. Coba lagi.');
  }
}

Future<void> openDoctorReport(
  BuildContext context, {
  required AppUser patient,
  required ControlVisit visit,
  required DoctorReport report,
  DoctorReportService? service,
  PdfSharer sharer = sharePdfFile,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) =>
        DoctorReportPage(patient: patient, visit: visit, report: report, service: service, sharer: sharer),
  ),
);

/// Laporan satu halaman untuk dokter (AI-4), untuk ditunjukkan di HP atau
/// dibagikan sebagai PDF.
class DoctorReportPage extends StatelessWidget {
  const DoctorReportPage({
    super.key,
    required this.patient,
    required this.visit,
    required this.report,
    this.service,
    this.sharer = sharePdfFile,
  });

  final AppUser patient;
  final ControlVisit visit;

  /// Laporan yang dibuka. Jika laporan yang lebih baru tersedia di [service],
  /// yang lebih baru yang ditampilkan.
  final DoctorReport report;
  final DoctorReportService? service;
  final PdfSharer sharer;

  @override
  Widget build(BuildContext context) {
    final reports = service ?? doctorReports;
    return ListenableBuilder(
      listenable: reports,
      builder: (context, _) {
        final current = reports.stateOf(visit.id)?.report ?? report;
        final extras = current.extraQuestions(reports.questionsOf(visit.id));
        final updating = reports.isUpdating(visit.id);

        Future<void> share() => shareDoctorReport(
          context,
          report: current,
          patient: patient,
          visit: visit,
          extraQuestions: extras,
          sharer: sharer,
        );

        Future<void> update() async {
          final ok = await confirmDialog(
            context,
            title: 'Perbarui laporan?',
            message: 'Laporan disusun ulang dari catatan terbaru. Pertanyaan tambahan ikut dirangkum.',
            confirmLabel: 'Perbarui',
            danger: false,
          );
          if (!ok) return;
          final failed = await reports.regenerate(visit);
          if (context.mounted) showMessage(context, failed ?? 'Laporan sudah diperbarui.');
        }

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            title: const Text('Laporan untuk Dokter'),
            actions: [
              IconButton(
                tooltip: 'Bagikan PDF',
                onPressed: share,
                icon: const Icon(Icons.ios_share_rounded),
              ),
            ],
          ),
          body: PageBackground(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  if (!current.fromAi) ...[
                    const InfoNote(
                      icon: Icons.info_outline_rounded,
                      text: 'AI belum bisa menyusun kalimat laporan. Ini laporan dari data saja; '
                          'angka dan daftarnya tetap lengkap.',
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (current.needsCheck.isNotEmpty) ...[
                    _NeedsCheck(items: current.needsCheck),
                    const SizedBox(height: 12),
                  ],
                  _Header(patient: patient, visit: visit, report: current),
                  _Section(
                    title: 'Kepatuhan minum obat',
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              current.total == 0
                                  ? 'Belum ada dosis yang tercatat'
                                  : '${current.taken} dari ${current.total} dosis diminum',
                              key: const Key('doctor-report-adherence'),
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (current.total > 0)
                            StatusChip(
                              '${current.percent}%',
                              color: current.percent >= 80
                                  ? AppColors.green
                                  : current.percent >= 50
                                  ? AppColors.orange
                                  : AppColors.red,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(current.adherenceText, style: const TextStyle(height: 1.4)),
                    ],
                  ),
                  _Section(
                    title: 'Tensi dan gula darah',
                    children: [
                      _Stats(name: 'Tensi', unit: 'mmHg', stats: current.bloodPressure),
                      _Stats(name: 'Gula darah', unit: 'mg/dL', stats: current.sugar),
                      const SizedBox(height: 4),
                      Text(current.trendText, style: const TextStyle(height: 1.4)),
                    ],
                  ),
                  _Section(
                    title: 'Keluhan',
                    children: [
                      if (current.complaints.isEmpty)
                        const Text('Tidak ada keluhan yang dicatat.', style: TextStyle(color: AppColors.textSoft))
                      else
                        for (final complaint in current.complaints) _Bullet(complaint),
                    ],
                  ),
                  _Section(
                    title: 'Pertanyaan untuk dokter',
                    children: [
                      if (current.questions.isEmpty && extras.isEmpty)
                        const Text('Tidak ada pertanyaan.', style: TextStyle(color: AppColors.textSoft)),
                      for (var i = 0; i < current.questions.length; i++)
                        _Bullet(current.questions[i], marker: '${i + 1}.'),
                      for (var i = 0; i < extras.length; i++)
                        _Bullet(
                          extras[i].text,
                          marker: '${current.questions.length + i + 1}.',
                          tag: 'Tambahan',
                        ),
                    ],
                  ),
                  _Section(
                    title: 'Obat yang diminum',
                    children: [
                      if (current.medicines.isEmpty)
                        const Text('Tidak ada jadwal obat di periode ini.', style: TextStyle(color: AppColors.textSoft)),
                      for (final medicine in current.medicines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(medicine.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(medicine.rule, style: const TextStyle(color: AppColors.textSoft)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Disusun dari catatan ${current.period.label}${current.fromAi ? ' dengan bantuan AI' : ''}. '
                    'Angka dihitung aplikasi. Bukan diagnosis; keputusan obat tetap di tangan dokter.',
                    style: const TextStyle(color: AppColors.textSoft, fontSize: 12.5),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('doctor-report-share'),
                    onPressed: share,
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: const Text('Bagikan PDF'),
                  ),
                  const SizedBox(height: 8),
                  if (updating)
                    const _Working('Memperbarui dengan catatan terbaru…')
                  else
                    TextButton.icon(
                      key: const Key('doctor-report-update'),
                      onPressed: update,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Perbarui dengan catatan terbaru'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.patient, required this.visit, required this.report});

  final AppUser patient;
  final ControlVisit visit;
  final DoctorReport report;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(patient.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          _Line(Icons.event_rounded, 'Kontrol ${formatDate(visit.date)}'),
          _Line(Icons.local_hospital_rounded, [visit.place, visit.doctor].where((s) => s.trim().isNotEmpty).join(' · ')),
          _Line(Icons.date_range_rounded, 'Catatan ${report.period.label} (${report.period.days.length} hari)'),
          _Line(Icons.schedule_rounded, 'Dibuat ${formatShortDate(report.createdAt)}'),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSoft),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.textSoft))),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary)),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.name, required this.unit, required this.stats});

  final String name;
  final String unit;
  final ReadingStats? stats;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(14)),
      child: stats == null
          ? Text('$name: belum ada catatan', style: const TextStyle(color: AppColors.textSoft))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$name · rata-rata ${stats.average} $unit',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${stats.count} catatan · tertinggi ${stats.highest.value} (${formatShortDate(stats.highest.date)}) · '
                  'terendah ${stats.lowest.value} (${formatShortDate(stats.lowest.date)})',
                  style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
                Text(
                  'Awal ${stats.first.value} → akhir ${stats.last.value}',
                  style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
              ],
            ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.marker = '•', this.tag});

  final String text;
  final String marker;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 24, child: Text(marker, style: const TextStyle(fontWeight: FontWeight.w700))),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
          if (tag != null) ...[
            const SizedBox(width: 6),
            StatusChip(tag!, color: AppColors.blue),
          ],
        ],
      ),
    );
  }
}

class _NeedsCheck extends StatelessWidget {
  const _NeedsCheck({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.orange.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Periksa lagi sebelum dibagikan',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.orange),
          ),
          const SizedBox(height: 4),
          for (final item in items) Text('• $item'),
          const SizedBox(height: 4),
          const Text(
            'Pakai angka di kotak tensi dan kepatuhan, yang dihitung langsung dari catatan.',
            style: TextStyle(color: AppColors.textSoft, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

class _Working extends StatelessWidget {
  const _Working(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: const TextStyle(color: AppColors.textSoft))),
        ],
      ),
    );
  }
}
