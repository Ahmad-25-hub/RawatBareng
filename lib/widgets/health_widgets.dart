import 'package:flutter/material.dart';

import '../models/control_visit.dart';
import '../models/dose_log.dart';
import '../models/health_record.dart';
import '../theme.dart';
import '../utils.dart';
import 'common.dart';
import 'medication_widgets.dart';

/// Widget yang dipakai di dashboard pasien dan keluarga.

// ---------------- Obat hari ini (jadwal D2, status D4) ----------------

Color doseStatusColor(DoseStatus status) => switch (status) {
      DoseStatus.sudah => AppColors.green,
      DoseStatus.belum => AppColors.textSoft,
      DoseStatus.ditunda => AppColors.orange,
      DoseStatus.dilewati => AppColors.blue,
      DoseStatus.terlewat => AppColors.red,
    };

class DoseStatusChip extends StatelessWidget {
  const DoseStatusChip(this.status, {super.key});

  final DoseStatus status;

  @override
  Widget build(BuildContext context) => StatusChip(status.label, color: doseStatusColor(status));
}

/// Daftar dosis obat hari ini. Jika [onTapDose] diisi (mode pasien), setiap
/// baris bisa diketuk untuk mencatat minum.
class TodayDosesCard extends StatelessWidget {
  const TodayDosesCard({super.key, required this.doses, this.onTapDose});

  final List<Dose> doses;
  final ValueChanged<Dose>? onTapDose;

  @override
  Widget build(BuildContext context) {
    if (doses.isEmpty) {
      return const EmptyCard(
        icon: Icons.medication_outlined,
        text: 'Tidak ada jadwal minum obat hari ini.',
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Column(
        children: [
          for (final dose in doses)
            InkWell(
              onTap: onTapDose == null ? null : () => onTapDose!(dose),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                        dose.time,
                        maxLines: 1,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                    SoftIcon(
                      Icons.medication_rounded,
                      color: medicineColor(dose.schedule.medicineId),
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dose.schedule.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                          Text(
                            dose.note ?? '${dose.schedule.doseLabel} · ${dose.schedule.instructionLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: dose.note == null ? AppColors.textSoft : doseStatusColor(dose.status),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    DoseStatusChip(dose.status),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------- Jadwal kontrol (D6) ----------------

/// "hari ini", "besok", atau "6 hari lagi".
String countdownText(int daysLeft) {
  if (daysLeft == 0) return 'hari ini';
  if (daysLeft == 1) return 'besok';
  return '$daysLeft hari lagi';
}

/// Kotak tanggal kecil: bulan di atas, tanggal besar di bawah.
class DateBadge extends StatelessWidget {
  const DateBadge({super.key, required this.date, this.faded = false});

  final DateTime date;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final color = faded ? AppColors.textSoft : AppColors.primary;
    return Container(
      width: 60,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: faded ? AppColors.background : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(shortMonth(date), style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          Text('${date.day}', style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Kartu jadwal kontrol berikutnya di dashboard.
class ControlCard extends StatelessWidget {
  const ControlCard({super.key, required this.visit, this.onTap});

  final ControlVisit? visit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final visit = this.visit;
    if (visit == null) {
      return AppCard(
        onTap: onTap,
        child: const Row(
          children: [
            SoftIcon(Icons.event_busy_rounded, color: AppColors.textSoft, size: 48),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Belum ada jadwal kontrol',
                style: TextStyle(color: AppColors.textSoft, fontWeight: FontWeight.w600),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textSoft),
          ],
        ),
      );
    }

    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          DateBadge(date: visit.date),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatDate(visit.date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                  visit.doctor.isEmpty ? visit.place : '${visit.place} · ${visit.doctor}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusChip(
                      _capitalize(countdownText(visit.daysLeft)),
                      color: AppColors.primary,
                      icon: Icons.event_rounded,
                    ),
                    if (visit.needsReferralReminder)
                      const StatusChip('Urus rujukan', color: AppColors.orange, icon: Icons.assignment_rounded),
                    if (visit.referralReady)
                      const StatusChip('Rujukan siap', color: AppColors.green, icon: Icons.check_rounded),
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

String _capitalize(String text) => text[0].toUpperCase() + text.substring(1);

/// Pita oranye pengingat H-7 / H-3 untuk mengurus surat rujukan.
class ControlReminderBanner extends StatelessWidget {
  const ControlReminderBanner({super.key, required this.visit, required this.message, this.onTap});

  final ControlVisit visit;
  final String message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final urgent = visit.daysLeft <= 3;
    final color = urgent ? AppColors.red : AppColors.orange;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            SoftIcon(Icons.assignment_late_rounded, color: color, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kontrol ${countdownText(visit.daysLeft)}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: color),
                  ),
                  const SizedBox(height: 2),
                  Text(message, style: const TextStyle(fontSize: 13, color: AppColors.text, height: 1.4)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: color),
          ],
        ),
      ),
    );
  }
}

// ---------------- Catatan kesehatan (D7) ----------------

/// Ikon, warna, dan nama untuk tiap jenis catatan.
(IconData, Color, String) recordStyle(RecordType type) => switch (type) {
      RecordType.tensi => (Icons.favorite_rounded, AppColors.red, 'Tensi'),
      RecordType.gulaDarah => (Icons.water_drop_rounded, AppColors.orange, 'Gula darah'),
      RecordType.keluhan => (Icons.sick_rounded, AppColors.blue, 'Keluhan'),
    };

class LevelChip extends StatelessWidget {
  const LevelChip(this.level, {super.key});

  final RecordLevel level;

  @override
  Widget build(BuildContext context) {
    return switch (level) {
      RecordLevel.rendah => const StatusChip('Rendah', color: AppColors.blue),
      RecordLevel.normal => const StatusChip('Normal', color: AppColors.green),
      RecordLevel.tinggi => const StatusChip('Tinggi', color: AppColors.orange),
    };
  }
}

/// Kotak kecil berisi satu angka kesehatan terakhir, misalnya tensi.
class HealthStatTile extends StatelessWidget {
  const HealthStatTile({super.key, required this.type, required this.record, this.onTap});

  final RecordType type;
  final HealthRecord? record;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = recordStyle(type);
    final record = this.record;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIcon(icon, color: color, size: 40),
              const Spacer(),
              if (record?.level != null) LevelChip(record!.level!),
            ],
          ),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(color: AppColors.textSoft, fontSize: 13)),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(children: [
              TextSpan(
                text: record?.valueText ?? '-',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              TextSpan(
                text: ' ${record?.unit ?? ''}',
                style: const TextStyle(fontSize: 13, color: AppColors.textSoft, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
          Text(
            record == null ? 'Belum dicatat' : '${dayLabel(record.time)}, ${formatTime(record.time)}',
            style: const TextStyle(color: AppColors.textSoft, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Grafik batang sederhana untuk 7 catatan tensi terakhir (tanpa paket grafik).
class BloodPressureChart extends StatelessWidget {
  const BloodPressureChart({super.key, required this.records});

  /// Catatan tensi, yang terbaru di urutan pertama.
  final List<HealthRecord> records;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const EmptyCard(icon: Icons.show_chart_rounded, text: 'Belum ada catatan tensi.');
    }

    // Ambil 7 terakhir lalu urutkan dari yang lama ke yang baru (kiri ke kanan).
    final shown = records.take(7).toList().reversed.toList();
    final avgSys = (shown.map((r) => r.systolic!).reduce((a, b) => a + b) / shown.length).round();
    final avgDia = (shown.map((r) => r.diastolic!).reduce((a, b) => a + b) / shown.length).round();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rata-rata ${shown.length} catatan terakhir',
                      style: const TextStyle(fontSize: 13, color: AppColors.textSoft),
                    ),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: '$avgSys/$avgDia',
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                        ),
                        const TextSpan(
                          text: ' mmHg',
                          style: TextStyle(fontSize: 13, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
              LevelChip(bloodPressureLevel(avgSys, avgDia)),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 150,
            child: Row(
              children: [
                for (final record in shown)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${record.systolic}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            child: Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                // Batang latar
                                Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                // Batang nilai: 90–170 mmHg dipetakan ke tinggi 8–100%
                                FractionallySizedBox(
                                  heightFactor: ((record.systolic! - 90) / 80).clamp(0.08, 1.0),
                                  widthFactor: 1,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [AppColors.primaryLight, AppColors.primary],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          shortDay(record.time),
                          style: const TextStyle(fontSize: 12, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
