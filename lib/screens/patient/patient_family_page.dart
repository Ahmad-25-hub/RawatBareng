import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_user.dart';
import '../../models/family_link.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'patient_clinic_page.dart';

/// Tab "Keluarga" milik pasien: kode undangan, persetujuan, dan daftar keluarga.
/// Kode undangan yang sama dipakai petugas klinik; persetujuan klinik ada di
/// halaman "Klinik saya".
class PatientFamilyPage extends StatelessWidget {
  const PatientFamilyPage({super.key});

  @override
  Widget build(BuildContext context) {
    // ListenableBuilder membangun ulang layar setiap data akun berubah.
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final me = accounts.currentUser!;
        final waiting = accounts.linkedUsers(LinkStatus.menunggu);
        final linked = accounts.linkedUsers(LinkStatus.disetujui);

        return PageBackground(
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
              children: [
                const PageTitle(
                  title: 'Keluarga',
                  subtitle: 'Ajak keluarga ikut memantau obat dan kesehatanmu.',
                ),
                const SizedBox(height: 20),
                _InviteCodeCard(code: me.inviteCode ?? '------'),
                const SizedBox(height: 12),
                const ClinicShortcutCard(),
                if (waiting.isNotEmpty) ...[
                  const SectionTitle('Permintaan bergabung'),
                  for (final person in waiting) _RequestCard(person: person),
                ],
                const SectionTitle('Keluarga terhubung'),
                if (linked.isEmpty)
                  const EmptyCard(
                    icon: Icons.people_outline_rounded,
                    text: 'Belum ada keluarga yang terhubung. Bagikan kode di atas untuk mengajak mereka.',
                  )
                else
                  for (final person in linked) _LinkedCard(person: person),
                const SizedBox(height: 20),
                const InfoNote(
                  icon: Icons.lock_outline_rounded,
                  text: 'Keluarga hanya bisa melihat datamu setelah kamu setujui. '
                      'Kamu bisa mencabut aksesnya kapan saja.',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InviteCodeCard extends StatelessWidget {
  const _InviteCodeCard({required this.code});

  final String code;

  Future<void> copyCode(BuildContext context) async {
    await Clipboard.setData(ClipboardData(
      text: 'Halo! Masukkan kode $code di aplikasi RawatBareng supaya bisa ikut memantau obat saya.',
    ));
    if (context.mounted) {
      showMessage(context, 'Kode disalin. Tempel di WhatsApp untuk dikirim.');
    }
  }

  Future<void> renewCode(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Buat kode baru?',
      message: 'Kode lama tidak bisa dipakai lagi. Keluarga yang sudah terhubung tidak terpengaruh.',
      confirmLabel: 'Buat baru',
      danger: false,
    );
    if (ok) await accounts.renewInviteCode();
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          const Row(
            children: [
              SoftIcon(Icons.key_rounded, color: AppColors.primary, size: 44),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kode undangan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(
                      'Berikan ke keluarga atau petugas klinik',
                      style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              code,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: 10,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: () => copyCode(context),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Salin kode'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: () => renewCode(context),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Baru'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Permintaan dari keluarga yang menunggu persetujuan pasien.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.person});

  final AppUser person;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          children: [
            Row(
              children: [
                Avatar(name: person.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const Text(
                        'ingin ikut memantau kesehatanmu',
                        style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => accounts.removeLink(person),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => accounts.approve(person),
                    child: const Text('Setujui'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Keluarga yang sudah disetujui.
class _LinkedCard extends StatelessWidget {
  const _LinkedCard({required this.person});

  final AppUser person;

  Future<void> revoke(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Cabut akses?',
      message: '${person.name} tidak akan bisa melihat data kesehatanmu lagi.',
      confirmLabel: 'Cabut akses',
    );
    if (ok) await accounts.removeLink(person);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Avatar(name: person.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(person.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const StatusChip('Bisa melihat datamu', color: AppColors.green, icon: Icons.verified_rounded),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cabut akses',
              onPressed: () => revoke(context),
              icon: const Icon(Icons.link_off_rounded, color: AppColors.red),
            ),
          ],
        ),
      ),
    );
  }
}
