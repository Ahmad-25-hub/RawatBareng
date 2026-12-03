import 'package:flutter/material.dart';

import '../../data/sample_data.dart';
import '../../models/app_user.dart';
import '../../models/health_record.dart';
import '../../services/account_service.dart';
import '../../services/control_service.dart';
import '../../services/health_record_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/stock_widgets.dart';
import '../control/control_page.dart';
import '../health/health_records_page.dart';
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
  // Data contoh. Nanti diambil dari jadwal obat asli (D2–D4).
  final doses = SampleData.todayDoses();

  Dose? get nextDose => doses.where((d) => d.status == DoseStatus.belum).firstOrNull;

  void markTaken() {
    setState(() => nextDose!.status = DoseStatus.sudah);
    showMessage(context, 'Tercatat. Terima kasih sudah minum obat 💜');
  }

  void postpone() {
    showMessage(context, 'Baik, nanti diingatkan lagi 30 menit lagi');
  }

  @override
  Widget build(BuildContext context) {
    final user = accounts.currentUser!;
    final taken = doses.where((d) => d.status == DoseStatus.sudah).length;

    // Dibangun ulang setiap jadwal kontrol, catatan kesehatan, atau stok berubah.
    return ListenableBuilder(
      listenable: Listenable.merge([controls, healthRecords, medicineStocks]),
      builder: (context, _) {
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
                _NextDoseCard(dose: nextDose, onTaken: markTaken, onPostpone: postpone),
                const SizedBox(height: 16),
                _ProgressCard(taken: taken, total: doses.length),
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
                const SectionTitle('Jadwal hari ini'),
                TodayDosesCard(doses: doses),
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
  const _NextDoseCard({required this.dose, required this.onTaken, required this.onPostpone});

  final Dose? dose;
  final VoidCallback onTaken;
  final VoidCallback onPostpone;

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
            child: dose == null
                ? const Row(
                    children: [
                      Icon(Icons.celebration_rounded, color: Colors.white, size: 40),
                      SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Semua obat hari ini sudah diminum. Hebat!',
                          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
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
                          Text(
                            'Obat berikutnya · ${dose.time}',
                            style: const TextStyle(color: white70, fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${dose.medicine.name} ${dose.medicine.strength}',
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '1 tablet · ${dose.medicine.rule}',
                        style: const TextStyle(color: white70, fontSize: 16),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              onPressed: onTaken,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              icon: const Icon(Icons.check_rounded),
                              label: const Text('Sudah minum'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton(
                              onPressed: onPostpone,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: Colors.white.withValues(alpha: 0.12),
                                side: const BorderSide(color: Colors.white54, width: 1.5),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              child: const Text('Tunda'),
                            ),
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
      (Icons.medication_rounded, 'Jadwal Obat', AppColors.red, () => showSoon(context, 'Jadwal obat')),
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
