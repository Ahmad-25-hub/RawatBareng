import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/medication_schedule.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/medication_widgets.dart';
import 'medication_form_screen.dart';
import 'medicine_question_sheet.dart';

void openMedicationSchedule(
  BuildContext context,
  AppUser patient, {
  bool readOnly = false,
}) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          MedicationSchedulePage(patient: patient, readOnly: readOnly),
    ),
  );
}

/// Halaman jadwal obat (fitur D2).
///
/// Pasien bisa menambah, mengubah, dan menghapus jadwal. Keluarga hanya
/// melihat ([readOnly]); mengetuk obat membuka ringkasannya (AI-5).
class MedicationSchedulePage extends StatelessWidget {
  const MedicationSchedulePage({
    super.key,
    required this.patient,
    this.readOnly = false,
    this.scheduleService,
    this.stockService,
    this.clock,
  });

  final AppUser patient;
  final bool readOnly;

  /// Bisa diisi saat widget test agar tidak memakai service global.
  final MedicationScheduleService? scheduleService;
  final MedicineStockService? stockService;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final service = scheduleService ?? medicationSchedules;

    void openForm([MedicationSchedule? schedule]) => openMedicationForm(
      context,
      patient,
      schedule: schedule,
      scheduleService: service,
      stockService: stockService,
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Jadwal Obat')),
      floatingActionButton: readOnly
          ? null
          : FloatingActionButton.extended(
              onPressed: openForm,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah obat'),
            ),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: service,
            builder: (context, _) {
              final today = (clock ?? DateTime.now)();
              final active = service.activeOf(patient.id, date: today);
              final upcoming = service.upcomingOf(patient.id, date: today);
              final finished = service.finishedOf(patient.id, date: today);
              final todayDoses = service.dosesOn(patient.id, today);

              Widget card(MedicationSchedule schedule) => MedicationScheduleCard(
                schedule: schedule,
                today: today,
                onTap: readOnly
                    ? () => showMedicineQuestionSheet(
                        context,
                        medicineName: schedule.displayName,
                        autoRead: false,
                      )
                    : () => openForm(schedule),
              );

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                children: [
                  if (readOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Jadwal obat ${patient.shortName}. Ketuk obat untuk '
                        'melihat ringkasannya.',
                        style: const TextStyle(
                          color: AppColors.textSoft,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  _TodaySummary(
                    doseCount: todayDoses.length,
                    medicineCount: active.length,
                  ),
                  const SectionTitle('Sedang diminum'),
                  if (active.isEmpty)
                    EmptyCard(
                      icon: Icons.medication_outlined,
                      text: readOnly
                          ? 'Belum ada obat yang sedang diminum.'
                          : 'Belum ada obat yang sedang diminum. Tekan '
                                '"Tambah obat" untuk membuat jadwal.',
                    )
                  else
                    for (final schedule in active) card(schedule),
                  if (upcoming.isNotEmpty) ...[
                    const SectionTitle('Akan dimulai'),
                    for (final schedule in upcoming) card(schedule),
                  ],
                  if (finished.isNotEmpty) ...[
                    const SectionTitle('Sudah selesai'),
                    for (final schedule in finished) card(schedule),
                  ],
                  const SizedBox(height: 12),
                  const InfoNote(
                    icon: Icons.notifications_active_rounded,
                    text:
                        'Pengingat dibuat otomatis dari jadwal ini: tepat di '
                        'jam minum dan diulang 30 menit kemudian, hanya '
                        'selama tanggal mulai sampai tanggal selesai.',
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

/// Ringkasan singkat di atas daftar: berapa kali minum obat hari ini.
class _TodaySummary extends StatelessWidget {
  const _TodaySummary({required this.doseCount, required this.medicineCount});

  final int doseCount;
  final int medicineCount;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const SoftIcon(
            Icons.today_rounded,
            color: AppColors.primary,
            size: 48,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hari ini',
                  style: TextStyle(color: AppColors.textSoft, fontSize: 13),
                ),
                Text(
                  doseCount == 0
                      ? 'Tidak ada jadwal minum obat'
                      : '$doseCount kali minum obat',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (medicineCount > 0)
                  Text(
                    'dari $medicineCount obat yang sedang diminum',
                    style: const TextStyle(
                      color: AppColors.textSoft,
                      fontSize: 13,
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
