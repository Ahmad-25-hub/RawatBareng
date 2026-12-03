import 'package:flutter/material.dart';

import '../models/dose_record.dart';
import '../models/medication_schedule.dart';
import '../services/dose_log_service.dart';
import '../services/medicine_stock_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'common.dart';

/// Widget dan aksi catat minum (fitur D4).

/// Menjalankan "Sudah minum" lalu memberi tahu hasilnya.
Future<void> takeDose(
  BuildContext context,
  ScheduledDose dose, {
  DoseLogService? service,
}) async {
  final log = service ?? doseLogs;
  // Mencegah salah tekan pada dosis yang jamnya masih lama.
  if (dose.time.difference(DateTime.now()) > const Duration(hours: 1)) {
    final ok = await confirmDialog(
      context,
      title: 'Jam minumnya belum tiba',
      message:
          '${dose.schedule.displayName} dijadwalkan pukul '
          '${formatTime(dose.time)}. Sudah diminum sekarang?',
      confirmLabel: 'Ya, sudah',
      danger: false,
    );
    if (!ok) return;
  }

  final result = await log.markTaken(dose);
  if (!context.mounted || !result.isSaved) return;
  showMessage(context, switch (result.stockStatus) {
    StockConsumptionStatus.notFound =>
      'Tercatat. Stok obat ini belum diisi, jadi tidak dikurangi.',
    null => 'Tercatat. Stok akan diperbarui saat aplikasi dibuka lagi.',
    _ => 'Tercatat. Terima kasih sudah minum obat 💜',
  });
}

/// Menjalankan "Tunda" lalu memberi tahu kapan diingatkan lagi.
Future<void> postponeDose(
  BuildContext context,
  ScheduledDose dose, {
  DoseLogService? service,
}) async {
  final result = await (service ?? doseLogs).postpone(dose);
  if (!context.mounted) return;
  final until = result.record?.postponedUntil;
  showMessage(context, switch (result.status) {
    DoseActionStatus.saved when result.reminderScheduled =>
      'Ditunda. Diingatkan lagi pukul ${formatTime(until!)}.',
    DoseActionStatus.saved =>
      'Ditunda sampai ${formatTime(until!)}. Notifikasi tidak aktif, '
          'jadi buka aplikasi lagi nanti.',
    DoseActionStatus.postponeLimit =>
      'Sudah ditunda beberapa kali. Pilih Sudah atau Lewati.',
    DoseActionStatus.tooEarly => 'Jam minumnya belum tiba.',
    DoseActionStatus.rejected => 'Dosis ini sudah dicatat.',
  });
}

/// Menjalankan "Lewati" setelah pasien memastikan.
Future<void> skipDose(
  BuildContext context,
  ScheduledDose dose, {
  DoseLogService? service,
}) async {
  final ok = await confirmDialog(
    context,
    title: 'Lewati dosis ini?',
    message:
        '${dose.schedule.displayName} pukul ${formatTime(dose.time)} akan '
        'dicatat tidak diminum. Jika ada keluhan, hubungi dokter.',
    confirmLabel: 'Lewati',
  );
  if (!ok) return;
  final result = await (service ?? doseLogs).skip(dose);
  if (!context.mounted) return;
  showMessage(
    context,
    result.isSaved ? 'Dicatat sebagai dilewati.' : 'Dosis ini sudah dicatat.',
  );
}

/// Tombol besar Sudah / Tunda / Lewati.
///
/// Tombol Tunda dan Lewati yang tidak berlaku diberi nilai null (nonaktif).
class DoseActionButtons extends StatelessWidget {
  const DoseActionButtons({
    super.key,
    required this.onTaken,
    required this.onPostpone,
    required this.onSkip,
    this.onDark = false,
  });

  final VoidCallback? onTaken;
  final VoidCallback? onPostpone;
  final VoidCallback? onSkip;

  /// True jika diletakkan di atas kartu berwarna ungu.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(60);
    const text = TextStyle(fontSize: 18, fontWeight: FontWeight.w800);
    final secondary = OutlinedButton.styleFrom(
      minimumSize: size,
      textStyle: text,
      foregroundColor: onDark ? Colors.white : AppColors.primary,
      disabledForegroundColor: onDark ? Colors.white38 : null,
      side: BorderSide(
        color: onDark ? Colors.white54 : AppColors.primary,
        width: 1.5,
      ),
    );

    return Column(
      children: [
        FilledButton.icon(
          key: const Key('dose-taken-button'),
          onPressed: onTaken,
          style: FilledButton.styleFrom(
            minimumSize: size,
            textStyle: text,
            backgroundColor: onDark ? Colors.white : AppColors.primary,
            foregroundColor: onDark ? AppColors.primary : Colors.white,
          ),
          icon: const Icon(Icons.check_rounded, size: 26),
          label: const Text('Sudah minum'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('dose-postpone-button'),
                onPressed: onPostpone,
                style: secondary,
                child: const Text('Tunda'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                key: const Key('dose-skip-button'),
                onPressed: onSkip,
                style: secondary,
                child: const Text('Lewati'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Lembar bawah untuk mencatat dosis yang dipilih dari daftar hari ini.
Future<void> showDoseSheet(
  BuildContext context,
  ScheduledDose dose, {
  DoseLogService? service,
}) async {
  final log = service ?? doseLogs;
  final record = log.recordFor(dose.doseKey);
  if (record?.status == DoseStatus.sudah) {
    showMessage(
      context,
      'Sudah dicatat diminum pukul ${formatTime(record!.recordedAt)}.',
    );
    return;
  }

  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              dose.schedule.displayName,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Pukul ${formatTime(dose.time)} · ${dose.schedule.doseLabel} · '
              '${dose.schedule.instructionLabel}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSoft, fontSize: 15),
            ),
            const SizedBox(height: 20),
            DoseActionButtons(
              onTaken: () => Navigator.pop(sheet, 'taken'),
              onPostpone: log.canPostpone(dose)
                  ? () => Navigator.pop(sheet, 'postpone')
                  : null,
              onSkip: log.isDue(dose) && record?.status != DoseStatus.dilewati
                  ? () => Navigator.pop(sheet, 'skip')
                  : null,
            ),
          ],
        ),
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'taken':
      await takeDose(context, dose, service: log);
    case 'postpone':
      await postponeDose(context, dose, service: log);
    case 'skip':
      await skipDose(context, dose, service: log);
  }
}
