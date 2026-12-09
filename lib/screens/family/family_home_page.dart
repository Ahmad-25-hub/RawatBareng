import 'package:flutter/material.dart';

import '../../data/sample_data.dart';
import '../../models/app_user.dart';
import '../../models/dose_log.dart';
import '../../models/family_link.dart';
import '../../models/health_record.dart';
import '../../services/account_service.dart';
import '../../services/control_service.dart';
import '../../services/dose_log_service.dart';
import '../../services/health_record_service.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import '../../widgets/stock_widgets.dart';
import '../control/control_page.dart';
import '../health/health_records_page.dart';
import '../medication/medication_schedule_page.dart';
import '../stock/medicine_stock_page.dart';
import 'link_patient_screen.dart';

/// Dashboard keluarga: memantau kondisi pasien yang sudah tertaut.
class FamilyHomePage extends StatefulWidget {
  const FamilyHomePage({super.key});

  @override
  State<FamilyHomePage> createState() => _FamilyHomePageState();
}

class _FamilyHomePageState extends State<FamilyHomePage> {
  String? selectedId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([accounts, medicationSchedules, doseLogs, controls, healthRecords, medicineStocks]),
      builder: (context, _) {
        final me = accounts.currentUser!;
        final patients = accounts.linkedUsers(LinkStatus.disetujui);
        final waiting = accounts.linkedUsers(LinkStatus.menunggu);
        final patient = patients.where((p) => p.id == selectedId).firstOrNull ?? patients.firstOrNull;
        final nextControl = patient == null ? null : controls.nextOf(patient.id);
        final lastComplaint = patient == null ? null : healthRecords.latestOf(patient.id, RecordType.keluhan);
        final todayDoses = patient == null ? <Dose>[] : doseLogs.dosesOn(patient.id, DateTime.now());
        final missed = todayDoses.where((dose) => dose.status == DoseStatus.terlewat).toList();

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
                  '${me.shortName} 👋',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 20),
                if (patient == null)
                  _NoPatientCard(waitingCount: waiting.length)
                else ...[
                  if (patients.length > 1) ...[
                    _PatientSwitcher(
                      patients: patients,
                      selected: patient,
                      onSelect: (p) => setState(() => selectedId = p.id),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _PatientHeroCard(patient: patient),
                  const SizedBox(height: 16),
                  _AiSummaryBanner(patient: patient),
                  if (missed.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _MissedDoseBanner(patientName: patient.shortName, missed: missed),
                  ],
                  if (nextControl != null && nextControl.needsReferralReminder) ...[
                    const SizedBox(height: 12),
                    ControlReminderBanner(
                      visit: nextControl,
                      message: 'Bantu ${patient.shortName} mengurus surat rujukan sebelum kontrol.',
                      onTap: () => openControlPage(context, patient, readOnly: true),
                    ),
                  ],
                  SectionTitle(
                    'Obat hari ini',
                    action: 'Jadwal obat',
                    onAction: () => openMedicationSchedule(context, patient, readOnly: true),
                  ),
                  // Jadwal dari D2, status dari catatan minum pasien (D4).
                  TodayDosesCard(doses: todayDoses),
                  const SectionTitle('Riwayat 7 hari'),
                  _WeekHistoryCard(patientId: patient.id),
                  SectionTitle(
                    'Catatan kesehatan',
                    action: 'Lihat semua',
                    onAction: () => openHealthRecords(context, patient, readOnly: true),
                  ),
                  BloodPressureChart(
                    records: healthRecords.recordsOf(patient.id, type: RecordType.tensi),
                  ),
                  if (lastComplaint != null) ...[
                    const SizedBox(height: 12),
                    _ComplaintCard(record: lastComplaint),
                  ],
                  SectionTitle(
                    'Stok obat',
                    action: 'Lihat semua',
                    onAction: () => openMedicineStock(context, patient, readOnly: true),
                  ),
                  FamilyStockCard(summaries: medicineStocks.summariesOf(patient.id)),
                  const SectionTitle('Kontrol berikutnya'),
                  ControlCard(
                    visit: nextControl,
                    onTap: () => openControlPage(context, patient, readOnly: true),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tampil saat keluarga belum punya pasien yang disetujui.
class _NoPatientCard extends StatelessWidget {
  const _NoPatientCard({required this.waitingCount});

  final int waitingCount;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SoftIcon(Icons.family_restroom_rounded, color: AppColors.primary, size: 84),
          const SizedBox(height: 16),
          const Text(
            'Belum ada pasien terhubung',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Minta kode undangan dari orang tua atau keluarga yang ingin kamu pantau, lalu masukkan di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSoft, height: 1.5),
          ),
          if (waitingCount > 0) ...[
            const SizedBox(height: 16),
            StatusChip(
              '$waitingCount permintaan menunggu persetujuan',
              color: AppColors.orange,
              icon: Icons.hourglass_top_rounded,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => openLinkPatient(context),
            icon: const Icon(Icons.link_rounded),
            label: const Text('Tautkan pasien'),
          ),
        ],
      ),
    );
  }
}

/// Pilihan pasien jika keluarga memantau lebih dari satu orang.
class _PatientSwitcher extends StatelessWidget {
  const _PatientSwitcher({required this.patients, required this.selected, required this.onSelect});

  final List<AppUser> patients;
  final AppUser selected;
  final ValueChanged<AppUser> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final p in patients)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => onSelect(p),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                  decoration: BoxDecoration(
                    color: p.id == selected.id ? Colors.white : Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: p.id == selected.id ? AppColors.primary : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Avatar(name: p.name, size: 32),
                      const SizedBox(width: 8),
                      Text(
                        p.shortName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.id == selected.id ? AppColors.text : AppColors.textSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu utama: foto (inisial) pasien dan empat angka penting.
class _PatientHeroCard extends StatelessWidget {
  const _PatientHeroCard({required this.patient});

  final AppUser patient;

  @override
  Widget build(BuildContext context) {
    final tensi = healthRecords.latestOf(patient.id, RecordType.tensi);
    final sugar = healthRecords.latestOf(patient.id, RecordType.gulaDarah);

    // Angka "stok terendah" dihitung dari data D5, bukan angka contoh.
    int? lowestStockDays;
    for (final summary in medicineStocks.summariesOf(patient.id)) {
      final days = summary.daysRemaining;
      if (days != null && (lowestStockDays == null || days < lowestStockDays)) {
        lowestStockDays = days;
      }
    }
    final lowestStockText = lowestStockDays == null ? '-' : '$lowestStockDays hari';

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          SizedBox(
            width: 118,
            height: 150,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    alignment: const Alignment(0, -0.2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: Avatar.gradientFor(patient.name),
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Text(
                      Avatar.initialsOf(patient.name),
                      style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            patient.shortName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Stat(Icons.favorite_rounded, AppColors.red, tensi?.valueText ?? '-', 'Tensi'),
                    ),
                    Expanded(
                      child: _Stat(Icons.water_drop_rounded, AppColors.orange, sugar?.valueText ?? '-', 'Gula darah'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        Icons.check_circle_rounded,
                        AppColors.green,
                        doseLogs.adherenceOf(patient.id).label,
                        'Kepatuhan',
                      ),
                    ),
                    Expanded(
                      child: _Stat(Icons.medication_rounded, AppColors.primary, lowestStockText, 'Stok terendah'),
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

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.color, this.value, this.label);

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
      ],
    );
  }
}

/// Pita bergaris gradasi yang membuka ringkasan AI mingguan.
class _AiSummaryBanner extends StatelessWidget {
  const _AiSummaryBanner({required this.patient});

  final AppUser patient;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showAiSummary(context, patient),
      child: Container(
        padding: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(colors: [AppColors.primaryLight, AppColors.pink]),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18.5),
          ),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ringkasan AI minggu ini siap',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              const Text('Baca', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lembar bawah berisi ringkasan AI (contoh; nanti dibuat oleh fitur AI-3).
void showAiSummary(BuildContext context, AppUser patient) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEFE9FF), Colors.white],
          stops: [0, 0.35],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.primaryGradient,
                boxShadow: [BoxShadow(color: Color(0x557C5CFC), blurRadius: 20, offset: Offset(0, 8))],
              ),
              child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 16),
            const Text('Ringkasan AI', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Ringkasan untuk ', style: TextStyle(color: AppColors.textSoft)),
                Avatar(name: patient.name, size: 22),
                const SizedBox(width: 6),
                Text(patient.shortName, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              SampleData.weeklySummary(patient.shortName, doseLogs.adherenceOf(patient.id)),
              style: const TextStyle(fontSize: 15.5, height: 1.6),
            ),
            const SizedBox(height: 20),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Saran untuk minggu depan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 10),
            for (final tip in SampleData.suggestions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tip, style: const TextStyle(height: 1.4))),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Disusun AI dari catatan 7 hari terakhir. Bukan nasihat medis.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSoft),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Tujuh lingkaran berwarna untuk riwayat minum obat seminggu (data D4).
class _WeekHistoryCard extends StatelessWidget {
  const _WeekHistoryCard({required this.patientId});

  final String patientId;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    return AppCard(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final day in days)
                _DayDot(
                  day: shortDay(day),
                  result: doseLogs.dayResultOf(patientId, day, now: now),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              _Legend(AppColors.green, 'Lengkap'),
              _Legend(AppColors.orange, 'Sebagian'),
              _Legend(AppColors.red, 'Terlewat'),
              _Legend(AppColors.textSoft, 'Belum ada'),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.day, required this.result});

  final String day;
  final DayResult result;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (result) {
      DayResult.lengkap => (AppColors.green, Icons.check_rounded),
      DayResult.sebagian => (AppColors.orange, Icons.remove_rounded),
      DayResult.terlewat => (AppColors.red, Icons.close_rounded),
      DayResult.kosong => (AppColors.textSoft, Icons.more_horiz_rounded),
    };
    return Column(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 6),
        Text(
          day,
          style: const TextStyle(fontSize: 12, color: AppColors.textSoft, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
      ],
    );
  }
}

/// Keluhan terakhir yang dicatat pasien.
class _ComplaintCard extends StatelessWidget {
  const _ComplaintCard({required this.record});

  final HealthRecord record;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SoftIcon(Icons.sick_rounded, color: AppColors.blue, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keluhan terakhir · ${dayLabel(record.time)}, ${formatTime(record.time)}',
                  style: const TextStyle(color: AppColors.textSoft, fontSize: 12.5),
                ),
                const SizedBox(height: 4),
                Text(record.note, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Peringatan merah jika ada dosis hari ini yang terlewat.
/// Nanti dikirim juga sebagai notifikasi ke HP keluarga (FCM).
class _MissedDoseBanner extends StatelessWidget {
  const _MissedDoseBanner({required this.patientName, required this.missed});

  final String patientName;
  final List<Dose> missed;

  @override
  Widget build(BuildContext context) {
    final names = missed.map((dose) => '${dose.schedule.medicineName} ${dose.time}').join(', ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.red),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${missed.length} dosis terlewat hari ini',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.red),
                ),
                const SizedBox(height: 2),
                Text(
                  '$names. Coba hubungi $patientName untuk mengingatkan.',
                  style: const TextStyle(height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
