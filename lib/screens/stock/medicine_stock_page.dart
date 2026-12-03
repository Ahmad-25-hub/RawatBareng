import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/stock_widgets.dart';
import 'stock_editor_sheet.dart';

void openMedicineStock(
  BuildContext context,
  AppUser patient, {
  bool readOnly = false,
}) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => MedicineStockPage(patient: patient, readOnly: readOnly),
    ),
  );
}

/// Halaman stok obat (fitur D5).
///
/// Pasien dapat menambah dan mengubah stok. Keluarga hanya melihat
/// ([readOnly] = true).
class MedicineStockPage extends StatelessWidget {
  const MedicineStockPage({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.stockService,
  });

  final AppUser patient;
  final bool readOnly;

  /// Bisa diisi saat widget test agar tidak memakai service global.
  final MedicineStockService? stockService;

  @override
  Widget build(BuildContext context) {
    final service = stockService ?? medicineStocks;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Stok Obat')),
      floatingActionButton: readOnly
          ? null
          : FloatingActionButton.extended(
              onPressed: () =>
                  openAddStockSheet(context, patient, stockService: service),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah stok'),
            ),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: service,
            builder: (context, _) {
              final summaries = service.summariesOf(patient.id);

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                children: [
                  if (readOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Stok obat ${patient.shortName}',
                        style: const TextStyle(
                          color: AppColors.textSoft,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  const InfoNote(
                    icon: Icons.info_outline_rounded,
                    text:
                        'Stok hanya berkurang setelah dosis dikonfirmasi '
                        'benar-benar diminum. Membuka notifikasi atau membuka '
                        'aplikasi tidak mengurangi stok.',
                  ),
                  const SizedBox(height: 16),
                  if (summaries.isEmpty)
                    EmptyCard(
                      icon: Icons.inventory_2_rounded,
                      text: readOnly
                          ? 'Belum ada data stok obat.'
                          : 'Belum ada stok obat. Tekan "Tambah stok" untuk '
                                'mencatat obat yang dibeli atau ditebus.',
                    )
                  else
                    for (final summary in summaries) ...[
                      MedicineStockCard(
                        summary: summary,
                        onAdd: readOnly
                            ? null
                            : () => openAddStockSheet(
                                context,
                                patient,
                                stockService: service,
                              ),
                        onEdit: readOnly
                            ? null
                            : () => openEditStockSheet(
                                context,
                                patient,
                                summary.stock,
                                stockService: service,
                              ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  const SizedBox(height: 8),
                  const InfoNote(
                    icon: Icons.notifications_active_rounded,
                    text:
                        'Peringatan stok menipis muncul ketika persediaan '
                        'diperkirakan cukup untuk 7 hari atau kurang. '
                        'Perkiraan dihitung dari jadwal obat, bukan angka tetap.',
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
