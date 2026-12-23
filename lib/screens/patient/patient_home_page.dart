import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/dose_log.dart';
import '../../models/health_record.dart';
import '../../services/account_service.dart';
import '../../services/control_service.dart';
import '../../services/dose_log_service.dart';
import '../../services/health_record_service.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/stock_widgets.dart';
import '../control/control_page.dart';
import '../dose/dose_actions.dart';
import '../dose/voice_answer_sheet.dart';
import '../dose/voice_report_sheet.dart';
import '../health/health_records_page.dart';
import '../medication/medication_schedule_page.dart';
import '../medication/medicine_question_sheet.dart';
import '../reminder/reminder_page.dart';
import '../stock/medicine_stock_page.dart';

/// Dashboard pasien. Huruf dan tombol dibuat besar agar nyaman untuk lansia.
class PatientHomePage extends StatelessWidget {
  const PatientHomePage({super.key, required this.onOpenFamily});

  final VoidCallback onOpenFamily;

  @override
  Widget build(BuildContext context) {
    final user = accounts.currentUser!;

    // Dibangun ulang setiap jadwal obat, catatan minum, jadwal kontrol,
    // catatan kesehatan, atau stok berubah.
    return ListenableBuilder(
      listenable: Listenable.merge([medicationSchedules, doseLogs, controls, healthRecords, medicineStocks]),
      builder: (context, _) {
        final doses = doseLogs.dosesOn(user.id, DateTime.now());
        final nextDose = doses.where((d) => d.status.isOpen).firstOrNull;
        final taken = doses.where((d) => d.status == DoseStatus.sudah).length;
        final nextControl = controls.nextOf(user.id);
        final stockSummaries = medicineStocks.summariesOf(user.id);

        return PageBackground(
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              children: [
                const TopBar(),
                const SizedBox(height: 24),
                Text('${greeting()},', style: const TextStyle(fontSize: 16, color: AppColors.textSoft)),
                Text(
                  '${user.shortName} 👋',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 20),
                _NextDoseCard(
                  dose: nextDose,
                  hasDoses: doses.isNotEmpty,
                  allTaken: doses.isNotEmpty && taken == doses.length,
                  onAnswer: (status) => answerDose(context, nextDose!, status),
                  onVoice: () => showVoiceAnswerSheet(context, nextDose!),
                  onOpenSchedule: () => openMedicationSchedule(context, user),
                ),
                const SizedBox(height: 16),
                VoiceReportCard(onTap: () => showVoiceReportSheet(context, user)),
                if (doses.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _ProgressCard(taken: taken, total: doses.length),
                ],
                if (hasStockWarning(stockSummaries)) ...[
                  const SizedBox(height: 16),
                  StockAlertBanner(
                    summaries: stockSummaries,
                    onTap: () => openMedicineStock(context, user),
                  ),
                ],
                if (nextControl != null && nextControl.needsReferralReminder) ...[
                  const SizedBox(height: 16),
                  ControlReminderBanner(
                    visit: nextControl,
                    message: 'Siapkan surat rujukan dari sekarang supaya obat tidak sampai habis.',
                    onTap: () => openControlPage(context, user),
                  ),
                ],
                const SectionTitle('Menu'),
                _MenuGrid(patient: user, onOpenFamily: onOpenFamily),
                SectionTitle(
                  'Jadwal hari ini',
                  action: 'Atur jadwal',
                  onAction: () => openMedicationSchedule(context, user),
                ),
                TodayDosesCard(doses: doses, onTapDose: (dose) => showDoseSheet(context, dose)),
                SectionTitle(
                  'Kesehatan terakhir',
                  action: 'Catat',
                  onAction: () => openHealthRecords(context, user),
                ),
                Row(
                  children: [
                    Expanded(
                      child: HealthStatTile(
                        type: RecordType.tensi,
                        record: healthRecords.latestOf(user.id, RecordType.tensi),
                        onTap: () => openHealthRecords(context, user),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: HealthStatTile(
                        type: RecordType.gulaDarah,
                        record: healthRecords.latestOf(user.id, RecordType.gulaDarah),
                        onTap: () => openHealthRecords(context, user),
                      ),
                    ),
                  ],
                ),
                const SectionTitle('Kontrol berikutnya'),
                ControlCard(visit: nextControl, onTap: () => openControlPage(context, user)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Kartu ungu besar: obat yang harus diminum berikutnya.
class _NextDoseCard extends StatelessWidget {
  const _NextDoseCard({
    required this.dose,
    required this.hasDoses,
    required this.allTaken,
    required this.onAnswer,
    required this.onVoice,
    required this.onOpenSchedule,
  });

  final Dose? dose;

  /// False jika hari ini tidak ada jadwal obat sama sekali.
  final bool hasDoses;

  /// True jika semua dosis hari ini sudah diminum.
  final bool allTaken;
  final ValueChanged<DoseStatus> onAnswer;

  /// Menjawab dengan suara (AI-2).
  final VoidCallback onVoice;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final dose = this.dose;
    const white70 = Color(0xD9FFFFFF);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(color: Color(0x557C5CFC), blurRadius: 24, offset: Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          // Hiasan ikon besar transparan di pojok kanan atas
          Positioned(
            right: -24,
            top: -24,
            child: Icon(
              Icons.medication_rounded,
              size: 150,
              color: Colors.white.withValues(alpha: 0.1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: !hasDoses
                ? _NoScheduleContent(onOpenSchedule: onOpenSchedule)
                : dose == null
                ? Row(
                    children: [
                      Icon(
                        allTaken ? Icons.celebration_rounded : Icons.task_alt_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          allTaken
                              ? 'Semua obat hari ini sudah diminum. Hebat!'
                              : 'Tidak ada obat yang menunggu lagi hari ini.',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.alarm_rounded, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              dose.status == DoseStatus.ditunda
                                  ? 'Ditunda · ${dose.time}'
                                  : 'Obat berikutnya · ${dose.time}',
                              style: const TextStyle(color: white70, fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        dose.schedule.displayName,
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${dose.schedule.doseLabel} · ${dose.schedule.instructionLabel}',
                        style: const TextStyle(color: white70, fontSize: 16),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => onAnswer(DoseStatus.sudah),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                        ),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Sudah minum'),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (dose.isDue) ...[
                            Expanded(child: _GhostButton('Tunda', () => onAnswer(DoseStatus.ditunda))),
                            const SizedBox(width: 10),
                          ],
                          Expanded(child: _GhostButton('Lewati', () => onAnswer(DoseStatus.dilewati))),
                          const SizedBox(width: 10),
                          IconButton(
                            key: const Key('voice-answer-button'),
                            tooltip: 'Jawab dengan suara',
                            onPressed: onVoice,
                            style: IconButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: Colors.white.withValues(alpha: 0.12),
                              side: const BorderSide(color: Colors.white54, width: 1.5),
                              minimumSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.mic_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Tombol transparan bergaris putih di atas kartu ungu.
class _GhostButton extends StatelessWidget {
  const _GhostButton(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        side: const BorderSide(color: Colors.white54, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(label),
    );
  }
}

/// Isi kartu ungu saat hari ini belum ada jadwal obat.
class _NoScheduleContent extends StatelessWidget {
  const _NoScheduleContent({required this.onOpenSchedule});

  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.event_note_rounded, color: Colors.white, size: 40),
            SizedBox(width: 16),
            Expanded(
              child: Text(
                'Belum ada jadwal obat hari ini',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Masukkan obat dari apotek supaya pengingat bisa berbunyi tepat waktu.',
          style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: onOpenSchedule,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.primary,
          ),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Atur jadwal obat'),
        ),
      ],
    );
  }
}

/// Lingkaran progres: berapa obat yang sudah diminum hari ini.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.taken, required this.total});

  final int taken;
  final int total;

  @override
  Widget build(BuildContext context) {
    final allDone = taken == total;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: taken / total,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  color: allDone ? AppColors.green : AppColors.primary,
                  backgroundColor: AppColors.primarySoft,
                ),
                Center(
                  child: Text('$taken/$total', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Progres hari ini', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  allDone ? 'Semua obat sudah diminum 🎉' : '$taken dari $total obat sudah diminum',
                  style: const TextStyle(color: AppColors.textSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Menu utama pasien. Sebagian besar fitur menyusul.
class _MenuGrid extends StatelessWidget {
  const _MenuGrid({required this.patient, required this.onOpenFamily});

  final AppUser patient;
  final VoidCallback onOpenFamily;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.medication_rounded, 'Jadwal Obat', AppColors.red, () => openMedicationSchedule(context, patient)),
      (Icons.inventory_2_rounded, 'Stok Obat', AppColors.orange, () => openMedicineStock(context, patient)),
      (Icons.alarm_rounded, 'Pengingat', AppColors.blue, () => openReminderPage(context, patient)),
      (Icons.monitor_heart_rounded, 'Kesehatan', AppColors.blue, () => openHealthRecords(context, patient)),
      (Icons.event_available_rounded, 'Kontrol', AppColors.green, () => openControlPage(context, patient)),
      (Icons.people_alt_rounded, 'Keluarga', AppColors.primary, onOpenFamily),
      (
        Icons.auto_awesome_rounded,
        'Tanya Obat',
        AppColors.pink,
        () => showMedicineQuestionSheet(context, medicines: activeMedicineNames(patient.id)),
      ),
    ];

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 0.95,
      children: [
        for (final (icon, label, color, onTap) in items)
          AppCard(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SoftIcon(icon, color: color, size: 50),
                const SizedBox(height: 10),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
