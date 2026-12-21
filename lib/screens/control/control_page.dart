import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/control_visit.dart';
import '../../services/control_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import 'control_form_screen.dart';
import 'doctor_report_card.dart';

void openControlPage(BuildContext context, AppUser patient, {bool readOnly = false}) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ControlPage(patient: patient, readOnly: readOnly)),
  );
}

/// Halaman jadwal kontrol (fitur D6).
/// Pasien bisa menambah dan mengubah. Keluarga hanya melihat ([readOnly]).
class ControlPage extends StatelessWidget {
  const ControlPage({super.key, required this.patient, this.readOnly = false});

  final AppUser patient;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Jadwal Kontrol')),
      floatingActionButton: readOnly
          ? null
          : FloatingActionButton.extended(
              onPressed: () => openControlForm(context, patient),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah jadwal'),
            ),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: controls,
            builder: (context, _) {
              final upcoming = controls.upcomingOf(patient.id);
              final history = controls.historyOf(patient.id);

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  if (readOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Jadwal kontrol ${patient.shortName}',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 15),
                      ),
                    ),
                  if (upcoming.isEmpty)
                    EmptyCard(
                      icon: Icons.event_busy_rounded,
                      text: readOnly
                          ? 'Belum ada jadwal kontrol.'
                          : 'Belum ada jadwal kontrol. Tekan "Tambah jadwal" untuk menambahkan.',
                    )
                  else ...[
                    _NextControlCard(patient: patient, visit: upcoming.first, readOnly: readOnly),
                    const SizedBox(height: 16),
                    // AI-4: pasien dan keluarga sama-sama bisa membuka laporan
                    // dan menambahkan pertanyaan untuk dokter.
                    DoctorReportCard(patient: patient, visit: upcoming.first),
                    if (upcoming.length > 1) ...[
                      const SectionTitle('Jadwal lainnya'),
                      for (final visit in upcoming.skip(1))
                        _ControlTile(patient: patient, visit: visit, readOnly: readOnly),
                    ],
                  ],
                  const SectionTitle('Riwayat kontrol'),
                  if (history.isEmpty)
                    const EmptyCard(icon: Icons.history_rounded, text: 'Belum ada riwayat kontrol.')
                  else
                    for (final visit in history)
                      _ControlTile(patient: patient, visit: visit, readOnly: readOnly),
                  const SizedBox(height: 20),
                  const InfoNote(
                    icon: Icons.notifications_active_rounded,
                    text: 'Mulai H-7 sebelum kontrol, pasien dan keluarga diingatkan '
                        'untuk mengurus surat rujukan. Mulai H-3, laporan untuk dokter '
                        'disiapkan otomatis.',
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

/// Kartu besar untuk kontrol yang paling dekat.
class _NextControlCard extends StatelessWidget {
  const _NextControlCard({required this.patient, required this.visit, required this.readOnly});

  final AppUser patient;
  final ControlVisit visit;
  final bool readOnly;

  Future<void> markDone(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Sudah kontrol?',
      message: 'Jadwal ini akan dipindah ke riwayat.',
      confirmLabel: 'Ya, sudah',
      danger: false,
    );
    if (!ok) return;
    final failed = await controls.markDone(visit);
    if (!context.mounted) return;
    if (failed != null) return showControlError(context, failed);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Tercatat. Jangan lupa masukkan jadwal kontrol berikutnya.'),
        action: SnackBarAction(label: 'Tambah', onPressed: () => openControlForm(context, patient)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DateBadge(date: visit.date),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kontrol berikutnya', style: TextStyle(color: AppColors.textSoft, fontSize: 13)),
                    Text(formatDate(visit.date), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    StatusChip(
                      countdownText(visit.daysLeft),
                      color: visit.daysLeft <= 3 ? AppColors.red : AppColors.primary,
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _InfoRow(icon: Icons.local_hospital_rounded, text: visit.place),
          if (visit.fromClinic)
            _InfoRow(
              icon: Icons.verified_rounded,
              text: 'Dijadwalkan oleh ${visit.clinicName ?? 'klinik'}',
            ),
          if (visit.doctor.isNotEmpty) _InfoRow(icon: Icons.medical_services_rounded, text: visit.doctor),
          if (visit.note.isNotEmpty) _InfoRow(icon: Icons.sticky_note_2_rounded, text: visit.note),
          const SizedBox(height: 8),
          // Status surat rujukan
          Container(
            padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
            decoration: BoxDecoration(
              color: visit.referralReady ? AppColors.green.withValues(alpha: 0.08) : AppColors.background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(
                  visit.referralReady ? Icons.check_circle_rounded : Icons.assignment_rounded,
                  color: visit.referralReady ? AppColors.green : AppColors.orange,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    visit.referralReady ? 'Surat rujukan sudah siap' : 'Surat rujukan belum siap',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (readOnly)
                  const SizedBox(height: 44)
                else
                  Switch(
                    value: visit.referralReady,
                    onChanged: (ready) async {
                      final failed = await controls.setReferralReady(visit, ready);
                      if (failed != null && context.mounted) showControlError(context, failed);
                    },
                  ),
              ],
            ),
          ),
          if (!readOnly) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => openControlForm(context, patient, visit),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Ubah'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => markDone(context),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Sudah'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15, height: 1.3))),
        ],
      ),
    );
  }
}

/// Baris kecil untuk jadwal lain dan riwayat.
class _ControlTile extends StatelessWidget {
  const _ControlTile({required this.patient, required this.visit, required this.readOnly});

  final AppUser patient;
  final ControlVisit visit;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    // Tanggal sudah lewat tapi belum ditandai "sudah kontrol"
    final unconfirmed = !visit.done && !visit.isUpcoming;

    final Widget chip;
    if (visit.done) {
      chip = const StatusChip('Selesai', color: AppColors.green, icon: Icons.check_rounded);
    } else if (unconfirmed) {
      chip = const StatusChip('Belum dikonfirmasi', color: AppColors.orange);
    } else {
      chip = StatusChip(countdownText(visit.daysLeft), color: AppColors.primary);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: readOnly ? null : () => openControlForm(context, patient, visit),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            DateBadge(date: visit.date, faded: visit.done),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(visit.place, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (visit.fromClinic)
                    Text(
                      'Dari ${visit.clinicName ?? 'klinik'}',
                      style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  if (visit.doctor.isNotEmpty)
                    Text(
                      visit.doctor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSoft, fontSize: 13),
                    ),
                  const SizedBox(height: 6),
                  chip,
                ],
              ),
            ),
            if (unconfirmed && !readOnly)
              IconButton(
                tooltip: 'Tandai sudah kontrol',
                onPressed: () async {
                  final failed = await controls.markDone(visit);
                  if (failed != null && context.mounted) showControlError(context, failed);
                },
                icon: const Icon(Icons.check_circle_outline_rounded, color: AppColors.green),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pesan singkat saat perubahan jadwal kontrol gagal tersimpan.
void showControlError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
