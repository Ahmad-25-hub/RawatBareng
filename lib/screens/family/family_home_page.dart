import 'package:flutter/material.dart';

import '../../data/sample_data.dart';
import '../../models/app_user.dart';
import '../../models/family_link.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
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
      listenable: accounts,
      builder: (context, _) {
        final me = accounts.currentUser!;
        final patients = accounts.linkedUsers(LinkStatus.disetujui);
        final waiting = accounts.linkedUsers(LinkStatus.menunggu);
        final patient = patients.where((p) => p.id == selectedId).firstOrNull ?? patients.firstOrNull;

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
                  const SectionTitle('Obat hari ini'),
                  TodayDosesCard(doses: SampleData.todayDoses()),
                  const SectionTitle('Riwayat 7 hari'),
                  const _WeekHistoryCard(),
                  const SectionTitle('Tensi minggu ini'),
                  const _BloodPressureCard(),
                  const SectionTitle('Stok obat'),
                  const _StockCard(),
                  const SectionTitle('Kontrol berikutnya'),
                  const ControlCard(),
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
          const Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Stat(Icons.favorite_rounded, AppColors.red, SampleData.lastBloodPressure, 'Tensi'),
                    ),
                    Expanded(
                      child: _Stat(Icons.water_drop_rounded, AppColors.orange, SampleData.lastBloodSugar, 'Gula darah'),
                    ),
                  ],
                ),
                SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(Icons.check_circle_rounded, AppColors.green, SampleData.adherence, 'Kepatuhan'),
                    ),
                    Expanded(
                      child: _Stat(Icons.medication_rounded, AppColors.primary, '4 hari', 'Stok terendah'),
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
              SampleData.weeklySummary(patient.shortName),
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

/// Tujuh lingkaran berwarna untuk riwayat minum obat seminggu.
class _WeekHistoryCard extends StatelessWidget {
  const _WeekHistoryCard();

  @override
  Widget build(BuildContext context) {
    final days = SampleData.lastSevenDays;
    return AppCard(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++) _DayDot(day: days[i], result: SampleData.weekResults[i]),
            ],
          ),
          const SizedBox(height: 18),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Legend(AppColors.green, 'Lengkap'),
              SizedBox(width: 16),
              _Legend(AppColors.orange, 'Sebagian'),
              SizedBox(width: 16),
              _Legend(AppColors.red, 'Terlewat'),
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
        Text(day, style: const TextStyle(fontSize: 12, color: AppColors.textSoft, fontWeight: FontWeight.w600)),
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
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
      ],
    );
  }
}

/// Grafik batang sederhana untuk tensi sistolik 7 hari (tanpa paket grafik).
class _BloodPressureCard extends StatelessWidget {
  const _BloodPressureCard();

  @override
  Widget build(BuildContext context) {
    final days = SampleData.lastSevenDays;
    const values = SampleData.weekSystolic;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rata-rata', style: TextStyle(fontSize: 13, color: AppColors.textSoft)),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: SampleData.averageBloodPressure,
                          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text: ' mmHg',
                          style: TextStyle(fontSize: 13, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
              StatusChip('Sedikit tinggi', color: AppColors.orange, icon: Icons.trending_up_rounded),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 150,
            child: Row(
              children: [
                for (var i = 0; i < values.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${values[i]}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textSoft, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            child: Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                // Batang latar (abu-ungu)
                                Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                // Batang nilai: tinggi 100–160 mmHg dipetakan ke 10–100%
                                FractionallySizedBox(
                                  heightFactor: ((values[i] - 100) / 60).clamp(0.1, 1.0),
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
                          days[i],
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

/// Sisa stok tiap obat dan perkiraan kapan habis.
class _StockCard extends StatelessWidget {
  const _StockCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Column(
        children: [
          for (final medicine in SampleData.medicines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _StockRow(medicine: medicine),
            ),
        ],
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.medicine});

  final Medicine medicine;

  @override
  Widget build(BuildContext context) {
    final low = medicine.daysLeft <= 7;
    final color = low ? AppColors.orange : AppColors.green;

    return Row(
      children: [
        SoftIcon(Icons.medication_rounded, color: medicine.color, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${medicine.name} ${medicine.strength}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                  Text(
                    '${medicine.daysLeft} hari lagi',
                    style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (medicine.daysLeft / 30).clamp(0.0, 1.0),
                minHeight: 8,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 6),
              Text(
                low ? 'Sisa ${medicine.stock} tablet · segera tebus obat' : 'Sisa ${medicine.stock} tablet',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
