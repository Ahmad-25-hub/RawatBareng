import 'package:flutter/material.dart';

import '../models/medicine_stock.dart';
import '../theme.dart';
import '../utils.dart';
import 'common.dart';

/// True jika ada obat yang menipis atau habis.
bool hasStockWarning(List<MedicineStockSummary> summaries) => summaries.any(
  (summary) =>
      summary.level == StockLevel.menipis || summary.level == StockLevel.habis,
);

/// Pita peringatan stok menipis di dashboard pasien.
class StockAlertBanner extends StatelessWidget {
  const StockAlertBanner({super.key, required this.summaries, this.onTap});

  final List<MedicineStockSummary> summaries;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final warning = summaries
        .where(
          (summary) =>
              summary.level == StockLevel.menipis ||
              summary.level == StockLevel.habis,
        )
        .firstOrNull;
    if (warning == null) return const SizedBox.shrink();

    final stock = warning.stock;
    final habis = warning.level == StockLevel.habis;
    final color = habis ? AppColors.red : AppColors.orange;
    final title = habis
        ? 'Stok ${stock.medicineName} habis'
        : 'Stok ${stock.medicineName} menipis';
    final detail = habis
        ? 'Segera tebus obat agar konsumsi tidak terputus.'
        : 'Sisa ${stock.quantity} ${stock.unit} · perkiraan habis dalam '
              '${warning.daysRemaining} hari. Segera tebus obat.';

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
            SoftIcon(Icons.inventory_2_rounded, color: color, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.text,
                      height: 1.35,
                    ),
                  ),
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

/// Warna status stok agar konsisten di halaman pasien dan keluarga.
Color stockLevelColor(StockLevel level) => switch (level) {
  StockLevel.aman => AppColors.green,
  StockLevel.menipis => AppColors.orange,
  StockLevel.habis => AppColors.red,
  StockLevel.tidakDiketahui => AppColors.textSoft,
};

String stockLevelLabel(StockLevel level) => switch (level) {
  StockLevel.aman => 'Stok aman',
  StockLevel.menipis => 'Stok menipis',
  StockLevel.habis => 'Stok habis',
  StockLevel.tidakDiketahui => 'Belum ada jadwal',
};

IconData stockLevelIcon(StockLevel level) => switch (level) {
  StockLevel.aman => Icons.check_circle_rounded,
  StockLevel.menipis => Icons.warning_amber_rounded,
  StockLevel.habis => Icons.error_rounded,
  StockLevel.tidakDiketahui => Icons.help_outline_rounded,
};

class StockStatusChip extends StatelessWidget {
  const StockStatusChip(this.level, {super.key});

  final StockLevel level;

  @override
  Widget build(BuildContext context) {
    final color = stockLevelColor(level);
    return StatusChip(
      stockLevelLabel(level),
      color: color,
      icon: stockLevelIcon(level),
    );
  }
}

/// Kalimat perkiraan habis yang dipakai di kedua dashboard.
String stockEstimateText(MedicineStockSummary summary) {
  final runOut = summary.runOutDate;
  if (summary.stock.quantity <= 0) return 'Stok sudah habis';
  if (runOut == null) return 'Perkiraan habis belum bisa dihitung';

  if (summary.daysRemaining == 0) return 'Perkiraan habis hari ini';
  return 'Perkiraan habis ${formatDate(runOut)} '
      '(${summary.daysRemaining} hari lagi)';
}

/// Kartu stok lengkap untuk halaman pasien.
class MedicineStockCard extends StatelessWidget {
  const MedicineStockCard({
    super.key,
    required this.summary,
    this.onAdd,
    this.onEdit,
  });

  final MedicineStockSummary summary;
  final VoidCallback? onAdd;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final stock = summary.stock;
    final color = stockLevelColor(summary.level);
    final progress = summary.daysRemaining == null
        ? 0.0
        : (summary.daysRemaining! / 30).clamp(0.0, 1.0);

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIcon(Icons.medication_rounded, color: color, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stock.medicineName} ${stock.strength}'.trim(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sisa ${stock.quantity} ${stock.unit}',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              StockStatusChip(summary.level),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            stockEstimateText(summary),
            style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  summary.canEstimate
                      ? 'Konsumsi ${summary.dailyDose} ${stock.unit}/hari · '
                            'diperbarui ${dayLabel(stock.updatedAt)}'
                      : 'Tambahkan jadwal obat agar perkiraan habis muncul.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSoft,
                  ),
                ),
              ),
              if (onAdd != null)
                TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'),
                ),
              if (onEdit != null)
                IconButton(
                  onPressed: onEdit,
                  tooltip: 'Ubah jumlah stok',
                  icon: const Icon(Icons.edit_rounded, size: 20),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Daftar stok ringkas untuk dashboard keluarga (hanya baca).
class FamilyStockCard extends StatelessWidget {
  const FamilyStockCard({super.key, required this.summaries});

  final List<MedicineStockSummary> summaries;

  @override
  Widget build(BuildContext context) {
    if (summaries.isEmpty) {
      return const EmptyCard(
        icon: Icons.inventory_2_rounded,
        text: 'Belum ada data stok obat.',
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(
        children: [
          for (final summary in summaries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _FamilyStockRow(summary: summary),
            ),
        ],
      ),
    );
  }
}

class _FamilyStockRow extends StatelessWidget {
  const _FamilyStockRow({required this.summary});

  final MedicineStockSummary summary;

  @override
  Widget build(BuildContext context) {
    final stock = summary.stock;
    final color = stockLevelColor(summary.level);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SoftIcon(Icons.medication_rounded, color: color, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${stock.medicineName} ${stock.strength}'.trim(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    '${stock.quantity} ${stock.unit}',
                    style: TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  StockStatusChip(summary.level),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      stockEstimateText(summary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
