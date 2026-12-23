import 'package:flutter/material.dart';

import '../models/medication_schedule.dart';
import '../theme.dart';
import '../utils.dart';
import 'common.dart';

/// Widget jadwal obat (fitur D2) yang dipakai halaman pasien dan keluarga.

// Pink sengaja tidak dipakai karena terlalu mirip merah di layar kecil.
const _medicineColors = [
  AppColors.orange,
  AppColors.green,
  AppColors.primary,
  AppColors.red,
  AppColors.blue,
];

/// Warna tetap untuk satu obat, supaya obat yang sama selalu berwarna sama
/// di semua layar.
Color medicineColor(String medicineId) {
  // Hash sederhana yang hasilnya sama di Android, iOS, dan web.
  final hash = medicineId.codeUnits.fold(
    0,
    (h, code) => (h * 37 + code) & 0x7fffffff,
  );
  return _medicineColors[hash % _medicineColors.length];
}

/// Label dan warna status jadwal pada [today].
(String, Color) scheduleStatus(MedicationSchedule schedule, DateTime today) {
  if (schedule.notStartedOn(today)) {
    return ('Mulai ${formatShortDate(schedule.startDate)}', AppColors.blue);
  }
  if (schedule.endedBefore(today)) return ('Selesai', AppColors.textSoft);

  final daysLeft = dateOnly(
    schedule.endDate,
  ).difference(dateOnly(today)).inDays;
  if (daysLeft == 0) return ('Hari terakhir', AppColors.orange);
  if (daysLeft <= 3) return ('Sisa $daysLeft hari', AppColors.orange);
  return ('Aktif', AppColors.green);
}

/// Jam minum dalam bentuk label kecil, contoh: ⏰ 07.00.
class MedicationTimeChip extends StatelessWidget {
  const MedicationTimeChip(this.time, {super.key, this.color = AppColors.primary});

  final MedicationTime time;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.alarm_rounded, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            time.label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu satu jadwal obat di halaman Jadwal Obat.
class MedicationScheduleCard extends StatelessWidget {
  const MedicationScheduleCard({
    super.key,
    required this.schedule,
    required this.today,
    this.onTap,
  });

  final MedicationSchedule schedule;
  final DateTime today;

  /// Pasien: membuka formulir ubah. Keluarga: membuka ringkasan obat (AI-5).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = medicineColor(schedule.medicineId);
    final (statusLabel, statusColor) = scheduleStatus(schedule, today);
    final finished = schedule.endedBefore(today);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(18),
        child: Opacity(
          opacity: finished ? 0.6 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftIcon(Icons.medication_rounded, color: color, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          schedule.displayName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${schedule.doseLabel} · ${schedule.instructionLabel}',
                          style: const TextStyle(
                            color: AppColors.textSoft,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(statusLabel, color: statusColor),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final time in schedule.uniqueTimes)
                    MedicationTimeChip(time, color: color),
                ],
              ),
              const SizedBox(height: 12),
              _InfoLine(
                icon: Icons.date_range_rounded,
                text:
                    '${formatShortDate(schedule.startDate)} – '
                    '${formatShortDate(schedule.endDate)} · '
                    '${schedule.frequencyLabel}',
              ),
              if (schedule.note.isNotEmpty)
                _InfoLine(
                  icon: Icons.sticky_note_2_rounded,
                  text: schedule.note,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSoft),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.textSoft, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
