import 'package:flutter/material.dart';

import '../../models/dose_log.dart';
import '../../services/dose_log_service.dart';
import '../../services/medication_reminder_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/medication_widgets.dart';
import '../medication/medicine_question_sheet.dart';
import 'voice_answer_sheet.dart';

/// Mencatat jawaban pasien untuk satu dosis (D4), lalu meneruskannya ke
/// pengingat (D3) dan stok (D5):
/// - Sudah minum: pengingat dibatalkan, stok berkurang satu kali saja.
/// - Tunda: pengingat baru dipasang 30 menit lagi.
/// - Lewati: pengingat dibatalkan, stok tidak berubah.
///
/// [confirmSkip] false jika pasien sudah mengonfirmasi "Lewati" di tempat lain
/// (misalnya jawaban suara AI-2). [messagePrefix] ditambahkan di depan pesan.
Future<void> answerDose(
  BuildContext context,
  Dose dose,
  DoseStatus answer, {
  bool confirmSkip = true,
  String messagePrefix = '',
}) async {
  final schedule = dose.schedule;

  if (answer == DoseStatus.dilewati && confirmSkip) {
    final ok = await confirmDialog(
      context,
      title: 'Lewati dosis ini?',
      message: '${schedule.displayName} pukul ${dose.time} akan dicatat tidak diminum.',
      confirmLabel: 'Lewati',
    );
    if (!ok) return;
  }

  final message = await recordDoseAnswer(dose, answer);
  if (message != null && context.mounted) showMessage(context, '$messagePrefix$message');
}

/// Bagian pencatatan dari [answerDose], tanpa layar: catatan minum, pengingat,
/// dan stok. Mengembalikan pesan untuk pasien, atau null jika [answer] bukan
/// jawaban pasien.
Future<String?> recordDoseAnswer(Dose dose, DoseStatus answer) async {
  final scheduled = dose.scheduled;
  final schedule = dose.schedule;

  await doseLogs.record(scheduled, answer);

  switch (answer) {
    case DoseStatus.sudah:
      await medicationReminders.cancelForTakenDose(
        patientId: schedule.patientId,
        medicineId: schedule.medicineId,
        scheduledAt: scheduled.time,
        doseRecordId: dose.doseKey,
      );
      final result = await medicineStocks.consumeForTakenDose(
        patientId: schedule.patientId,
        medicineId: schedule.medicineId,
        doseRecordId: dose.doseKey,
        amount: schedule.doseAmount,
      );
      return result.status == StockConsumptionStatus.notFound
          ? 'Tercatat. Stok obat ini belum diisi, jadi tidak dikurangi.'
          : 'Tercatat. Terima kasih sudah minum obat 💜';
    case DoseStatus.ditunda:
      await medicationReminders.postponeDose(
        patientId: schedule.patientId,
        medicineId: schedule.medicineId,
        scheduledAt: scheduled.time,
      );
      return 'Baik, diingatkan lagi 30 menit lagi';
    case DoseStatus.dilewati:
      await medicationReminders.cancelDoseKey(dose.doseKey);
      return 'Dosis dicatat dilewati';
    default:
      return null;
  }
}

/// Lembar bawah saat pasien mengetuk satu dosis di "Jadwal hari ini".
void showDoseSheet(BuildContext context, Dose dose) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      void answer(DoseStatus status) {
        Navigator.pop(sheetContext);
        answerDose(context, dose, status);
      }

      final note = dose.note;
      final canAnswer = dose.status != DoseStatus.sudah && dose.status != DoseStatus.dilewati;

      return Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SoftIcon(Icons.medication_rounded, color: medicineColor(dose.schedule.medicineId), size: 64),
              const SizedBox(height: 14),
              Text(
                dose.schedule.displayName,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${dose.time} · ${dose.schedule.doseLabel} · ${dose.schedule.instructionLabel}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSoft),
              ),
              const SizedBox(height: 12),
              DoseStatusChip(dose.status),
              if (note != null) ...[
                const SizedBox(height: 6),
                Text(note, style: const TextStyle(color: AppColors.textSoft, fontSize: 13)),
              ],
              const SizedBox(height: 22),
              if (canAnswer) ...[
                FilledButton.icon(
                  onPressed: () => answer(DoseStatus.sudah),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Sudah minum'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (dose.status.isOpen && dose.isDue) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => answer(DoseStatus.ditunda),
                          child: const Text('Tunda'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => answer(DoseStatus.dilewati),
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
                        child: const Text('Lewati'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    showVoiceAnswerSheet(context, dose);
                  },
                  icon: const Icon(Icons.mic_rounded),
                  label: const Text('Jawab dengan suara'),
                ),
              ] else
                FilledButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Tutup')),
              TextButton.icon(
                key: const Key('dose-question-button'),
                onPressed: () {
                  Navigator.pop(sheetContext);
                  showMedicineQuestionSheet(context, medicineName: dose.schedule.displayName);
                },
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Ringkasan & tanya obat ini'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
