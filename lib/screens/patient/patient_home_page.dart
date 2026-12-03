import 'package:flutter/material.dart';

import '../../data/sample_data.dart';
import '../../models/app_user.dart';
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
import '../../widgets/dose_widgets.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/stock_widgets.dart';
import '../control/control_page.dart';
import '../dose/dose_history_page.dart';
import '../health/health_records_page.dart';
import '../medication/medication_schedule_page.dart';
import '../reminder/reminder_page.dart';
import '../stock/medicine_stock_page.dart';

/// Dashboard pasien. Huruf dan tombol dibuat besar agar nyaman untuk lansia.
class PatientHomePage extends StatefulWidget {
  const PatientHomePage({super.key, required this.onOpenFamily});

  final VoidCallback onOpenFamily;

  @override
  State<PatientHomePage> createState() => _PatientHomePageState();
}

class _PatientHomePageState extends State<PatientHomePage> {
  // Jadwal dari D2, status minum dari catatan D4.
  List<Dose> _todayDoses(String patientId) => [
    for (final scheduled in medicationSchedules.dosesOn(patientId, DateTime.now()))
      Dose(scheduled, doseLogs.statusOf(scheduled.doseKey)),
  ];

  /// Dosis yang masih perlu dijawab, urut dari waktu yang paling dekat.
  Dose? _nextDose(List<Dose> doses) {
    DateTime dueAt(Dose dose) =>
        doseLogs.recordFor(dose.doseKey)?.postponedUntil ?? dose.scheduled.time;
    final open = doses
        .where((d) => d.status == DoseStatus.belum || d.status == DoseStatus.ditunda)
        .toList()
      ..sort((a, b) => dueAt(a).compareTo(dueAt(b)));
    return open.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final user = accounts.currentUser!;

    // Dibangun ulang setiap jadwal obat, jadwal kontrol, catatan kesehatan,
    // atau stok berubah.
    return ListenableBuilder(
      listenable: Listenable.merge([medicationSchedules, doseLogs, controls, healthRecords, medicineStocks]),
      builder: (context, _) {
        final doses = _todayDoses(user.id);
        final nextDose = _nextDose(doses);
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
                  allTaken: taken == doses.length,
                  onTaken: () => takeDose(context, nextDose!.scheduled),
                  onPostpone: nextDose != null && doseLogs.canPostpone(nextDose.scheduled)
                      ? () => postponeDose(context, nextDose.scheduled)
                      : null,
                  onSkip: nextDose != null && doseLogs.isDue(nextDose.scheduled)
                      ? () => skipDose(context, nextDose.scheduled)
                      : null,
                  onOpenSchedule: () => openMedicationSchedule(context, user),
                ),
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
                _MenuGrid(patient: user, onOpenFamily: widget.onOpenFamily),
                SectionTitle(
                  'Jadwal hari ini',
                  action: 'Atur jadwal',
                  onAction: () => openMedicationSchedule(context, user),
                ),
                TodayDosesCard(
                  doses: doses,
                  onTapDose: (dose) => showDoseSheet(context, dose.scheduled),
                ),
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
    required this.onTaken,
    required this.onPostpone,
    required this.onSkip,
    required this.onOpenSchedule,
  });

  final Dose? dose;

  /// False jika hari ini tidak ada jadwal obat sama sekali.
  final bool hasDoses;

  /// True jika semua dosis hari ini tercatat diminum.
  final bool allTaken;
  final VoidCallback onTaken;
  final VoidCallback? onPostpone;
  final VoidCallback? onSkip;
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
                        allTaken ? Icons.celebration_rounded : Icons.fact_check_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          allTaken
                              ? 'Semua obat hari ini sudah diminum. Hebat!'
                              : 'Semua jadwal hari ini sudah tercatat. Ada dosis yang tidak diminum.',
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
                                  ? 'Ditunda · jadwal ${dose.time}'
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
                      DoseActionButtons(
                        onDark: true,
                        onTaken: onTaken,
                        onPostpone: onPostpone,
                        onSkip: onSkip,
                      ),
                    ],
                  ),
          ),
        ],
      ),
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
      (Icons.fact_check_rounded, 'Riwayat Minum', AppColors.green, () => openDoseHistory(context, patient)),
      (Icons.inventory_2_rounded, 'Stok Obat', AppColors.orange, () => openMedicineStock(context, patient)),
      (Icons.alarm_rounded, 'Pengingat', AppColors.blue, () => openReminderPage(context, patient)),
      (Icons.monitor_heart_rounded, 'Kesehatan', AppColors.blue, () => openHealthRecords(context, patient)),
      (Icons.event_available_rounded, 'Kontrol', AppColors.green, () => openControlPage(context, patient)),
      (Icons.people_alt_rounded, 'Keluarga', AppColors.primary, onOpenFamily),
      (Icons.auto_awesome_rounded, 'Tanya Obat', AppColors.pink, () => showSoon(context, 'Tanya obat')),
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
