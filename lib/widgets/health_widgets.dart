import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../theme.dart';
import '../utils.dart';
import 'common.dart';

/// Widget yang dipakai di dashboard pasien dan keluarga.

class DoseStatusChip extends StatelessWidget {
  const DoseStatusChip(this.status, {super.key});

  final DoseStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      DoseStatus.sudah => const StatusChip('Sudah', color: AppColors.green),
      DoseStatus.belum => const StatusChip('Belum', color: AppColors.textSoft),
      DoseStatus.terlewat => const StatusChip('Terlewat', color: AppColors.red),
    };
  }
}

/// Daftar dosis obat hari ini.
class TodayDosesCard extends StatelessWidget {
  const TodayDosesCard({super.key, required this.doses});

  final List<Dose> doses;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Column(
        children: [
          for (final dose in doses)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(dose.time, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                  SoftIcon(Icons.medication_rounded, color: dose.medicine.color, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dose.medicine.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        Text(
                          '${dose.medicine.strength} · ${dose.medicine.rule}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSoft, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  DoseStatusChip(dose.status),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu jadwal kontrol berikutnya.
class ControlCard extends StatelessWidget {
  const ControlCard({super.key});

  @override
  Widget build(BuildContext context) {
    final date = SampleData.nextControl;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text(
                  shortMonth(date),
                  style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${date.day}',
                  style: const TextStyle(color: AppColors.primary, fontSize: 26, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatDate(date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                const Text(
                  SampleData.controlPlace,
                  style: TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
                const SizedBox(height: 10),
                const StatusChip(
                  '${SampleData.daysToControl} hari lagi',
                  color: AppColors.primary,
                  icon: Icons.event_rounded,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kotak kecil berisi satu angka kesehatan, misalnya tensi.
class HealthStatTile extends StatelessWidget {
  const HealthStatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.unit,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftIcon(icon, color: color, size: 40),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(color: AppColors.textSoft, fontSize: 13)),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              TextSpan(
                text: ' $unit',
                style: const TextStyle(fontSize: 13, color: AppColors.textSoft, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
