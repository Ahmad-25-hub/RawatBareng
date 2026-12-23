import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/control_visit.dart';
import '../../models/dose_log.dart';
import '../../models/medicine_stock.dart';
import '../../services/account_service.dart';
import '../../services/control_service.dart';
import '../../services/dose_log_service.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../services/voice_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/stock_widgets.dart';
import '../control/control_page.dart';
import '../dose/dose_actions.dart';
import '../dose/voice_answer_sheet.dart';
import '../dose/voice_report_sheet.dart';
import '../health/health_records_page.dart';
import '../medication/medicine_question_sheet.dart';
import '../stock/medicine_stock_page.dart';

/// Beranda pasien saat Mode lansia (D8) aktif.
///
/// Hanya berisi yang paling penting: obat berikutnya dengan tombol besar,
/// tombol "Bacakan pengingat", daftar obat hari ini, dan satu tombol untuk
/// mencatat kesehatan. Teks hitam pekat di atas putih supaya kontras tinggi.
class ElderlyHomePage extends StatelessWidget {
  const ElderlyHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = accounts.currentUser!;

    return ListenableBuilder(
      listenable: Listenable.merge([medicationSchedules, doseLogs, controls, medicineStocks]),
      builder: (context, _) {
        final doses = doseLogs.dosesOn(user.id, DateTime.now());
        final nextDose = doses.where((d) => d.status.isOpen).firstOrNull;
        final nextControl = controls.nextOf(user.id);
        final soonControl = (nextControl?.needsReferralReminder ?? false) ? nextControl : null;
        final stocks = medicineStocks.summariesOf(user.id);

        return Container(
          color: Colors.white,
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
              children: [
                Text('${greeting()},', style: const TextStyle(fontSize: 20, color: AppColors.text)),
                Text(user.shortName, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                Text(formatDate(DateTime.now()), style: const TextStyle(fontSize: 16, color: AppColors.text)),
                const SizedBox(height: 20),
                _BigDoseCard(dose: nextDose, hasDoses: doses.isNotEmpty),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => voice.speak(reminderSpeech(user, nextDose, doses, soonControl, stocks)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary, width: 2),
                  ),
                  icon: const Icon(Icons.volume_up_rounded, size: 28),
                  label: const Text('Bacakan pengingat', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(height: 14),
                // AI-2 lapor bebas: obat, tensi, dan keluhan dalam satu kalimat.
                FilledButton.icon(
                  key: const Key('voice-report-button'),
                  onPressed: () => showVoiceReportSheet(context, user),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                  icon: const Icon(Icons.mic_rounded, size: 28),
                  label: const Text('Lapor dengan suara', style: TextStyle(fontSize: 18)),
                ),
                if (soonControl != null) ...[
                  const SizedBox(height: 14),
                  ControlReminderBanner(
                    visit: soonControl,
                    message: 'Siapkan surat rujukan dari sekarang.',
                    onTap: () => openControlPage(context, user),
                  ),
                ],
                if (hasStockWarning(stocks)) ...[
                  const SizedBox(height: 14),
                  StockAlertBanner(summaries: stocks, onTap: () => openMedicineStock(context, user)),
                ],
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 28, 4, 12),
                  child: Text('Obat hari ini', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                ),
                if (doses.isEmpty)
                  const Text(
                    'Tidak ada obat hari ini. Minta keluarga mengatur jadwal obat.',
                    style: TextStyle(fontSize: 17),
                  )
                else
                  for (final dose in doses) _BigDoseRow(dose: dose),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => openHealthRecords(context, user),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                    backgroundColor: AppColors.text,
                  ),
                  icon: const Icon(Icons.monitor_heart_rounded),
                  label: const Text('Catat tensi atau keluhan', style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(height: 14),
                // AI-5: ringkasan dan tanya jawab obat, lalu dibacakan.
                OutlinedButton.icon(
                  key: const Key('elderly-question-button'),
                  onPressed: () => showMedicineQuestionSheet(context, medicines: activeMedicineNames(user.id)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.text, width: 2),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: const Text('Tanya soal obat', style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Kalimat yang dibacakan tombol "Bacakan pengingat".
String reminderSpeech(
  AppUser user,
  Dose? nextDose,
  List<Dose> doses,
  ControlVisit? soonControl,
  List<MedicineStockSummary> stocks,
) {
  final parts = <String>[
    if (nextDose != null)
      doseSpeech(user.shortName, nextDose)
    else if (doses.isEmpty)
      '${user.shortName}, hari ini tidak ada jadwal obat.'
    else
      '${user.shortName}, semua obat hari ini sudah dicatat.',
  ];

  final missed = doses.where((d) => d.status == DoseStatus.terlewat).length;
  if (missed > 0) parts.add('Ada $missed obat yang terlewat hari ini.');

  if (soonControl != null) {
    parts.add(
      'Kontrol ke ${soonControl.place} ${countdownText(soonControl.daysLeft)}. '
      'Jangan lupa siapkan surat rujukan.',
    );
  }

  for (final summary in stocks) {
    if (summary.level == StockLevel.habis) {
      parts.add('Stok ${summary.stock.medicineName} sudah habis.');
    } else if (summary.level == StockLevel.menipis) {
      parts.add('Stok ${summary.stock.medicineName} hampir habis.');
    }
  }
  return parts.join(' ');
}

/// Kartu obat berikutnya dengan tombol besar Sudah / Tunda / Lewati.
class _BigDoseCard extends StatelessWidget {
  const _BigDoseCard({required this.dose, required this.hasDoses});

  final Dose? dose;
  final bool hasDoses;

  @override
  Widget build(BuildContext context) {
    final dose = this.dose;
    final decoration = BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: AppColors.primary, width: 2),
    );

    if (dose == null) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: decoration,
        child: Row(
          children: [
            const Icon(Icons.task_alt_rounded, color: AppColors.primary, size: 44),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                hasDoses ? 'Semua obat hari ini sudah dicatat.' : 'Hari ini tidak ada jadwal obat.',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dose.status == DoseStatus.ditunda ? 'Ditunda, jam ${dose.time}' : 'Minum obat jam ${dose.time}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
          const SizedBox(height: 8),
          Text(dose.schedule.displayName, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Text(
            '${dose.schedule.doseLabel}, ${dose.schedule.instructionLabel.toLowerCase()}',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => answerDose(context, dose, DoseStatus.sudah),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
              backgroundColor: AppColors.green,
            ),
            icon: const Icon(Icons.check_rounded, size: 30),
            label: const Text('Sudah minum', style: TextStyle(fontSize: 20)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (dose.isDue) ...[
                Expanded(
                  child: _BigOutlinedButton(
                    'Tunda',
                    AppColors.text,
                    () => answerDose(context, dose, DoseStatus.ditunda),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: _BigOutlinedButton(
                  'Lewati',
                  AppColors.red,
                  () => answerDose(context, dose, DoseStatus.dilewati),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // AI-2: cukup bilang "sudah", "nanti habis makan", atau keluhannya.
          OutlinedButton.icon(
            key: const Key('voice-answer-button'),
            onPressed: () => showVoiceAnswerSheet(context, dose),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary, width: 2),
            ),
            icon: const Icon(Icons.mic_rounded, size: 28),
            label: const Text('Jawab dengan suara', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}

class _BigOutlinedButton extends StatelessWidget {
  const _BigOutlinedButton(this.label, this.color, this.onPressed);

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(60),
        foregroundColor: color,
        side: BorderSide(color: color, width: 2),
      ),
      child: Text(label, style: const TextStyle(fontSize: 18)),
    );
  }
}

/// Satu baris obat hari ini: jam besar, nama obat, dan status dengan kata.
class _BigDoseRow extends StatelessWidget {
  const _BigDoseRow({required this.dose});

  final Dose dose;

  @override
  Widget build(BuildContext context) {
    final color = doseStatusColor(dose.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.text, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => showDoseSheet(context, dose),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text(dose.time, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dose.schedule.medicineName,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        dose.status.label,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: dose.status == DoseStatus.belum ? AppColors.text : color,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  switch (dose.status) {
                    DoseStatus.sudah => Icons.check_circle_rounded,
                    DoseStatus.terlewat => Icons.cancel_rounded,
                    DoseStatus.dilewati => Icons.remove_circle_rounded,
                    _ => Icons.radio_button_unchecked_rounded,
                  },
                  color: dose.status == DoseStatus.belum ? AppColors.text : color,
                  size: 34,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
