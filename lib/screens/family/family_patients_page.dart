import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/family_link.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'link_patient_screen.dart';

/// Tab "Pasien" milik keluarga: daftar pasien yang dipantau.
class FamilyPatientsPage extends StatelessWidget {
  const FamilyPatientsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final patients = accounts.linkedUsers(LinkStatus.disetujui);
        final waiting = accounts.linkedUsers(LinkStatus.menunggu);

        return PageBackground(
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
              children: [
                const PageTitle(
                  title: 'Pasien',
                  subtitle: 'Orang tua atau keluarga yang kamu pantau.',
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => openLinkPatient(context),
                  icon: const Icon(Icons.add_link_rounded),
                  label: const Text('Tautkan pasien baru'),
                ),
                if (waiting.isNotEmpty) ...[
                  const SectionTitle('Menunggu persetujuan'),
                  for (final p in waiting) _PatientCard(patient: p, waiting: true),
                ],
                const SectionTitle('Terhubung'),
                if (patients.isEmpty)
                  const EmptyCard(
                    icon: Icons.people_outline_rounded,
                    text: 'Belum ada pasien yang terhubung.',
                  )
                else
                  for (final p in patients) _PatientCard(patient: p, waiting: false),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.patient, required this.waiting});

  final AppUser patient;
  final bool waiting;

  Future<void> remove(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: waiting ? 'Batalkan permintaan?' : 'Hapus tautan?',
      message: waiting
          ? 'Permintaanmu ke ${patient.name} akan dibatalkan.'
          : 'Kamu tidak akan bisa memantau ${patient.name} lagi.',
      confirmLabel: waiting ? 'Batalkan' : 'Hapus',
    );
    if (ok) await accounts.removeLink(patient);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Avatar(name: patient.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(patient.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  waiting
                      ? const StatusChip('Menunggu persetujuan', color: AppColors.orange, icon: Icons.hourglass_top_rounded)
                      : const StatusChip('Terhubung', color: AppColors.green, icon: Icons.check_rounded),
                ],
              ),
            ),
            IconButton(
              tooltip: waiting ? 'Batalkan permintaan' : 'Hapus tautan',
              onPressed: () => remove(context),
              icon: Icon(
                waiting ? Icons.close_rounded : Icons.link_off_rounded,
                color: waiting ? AppColors.textSoft : AppColors.red,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
