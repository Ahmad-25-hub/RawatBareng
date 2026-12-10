import 'package:flutter/material.dart';

import '../../models/clinic_link.dart';
import '../../services/clinic_link_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';

void openPatientClinics(BuildContext context) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => const PatientClinicPage()));
}

/// Halaman "Klinik saya" milik pasien: menyetujui atau menolak permintaan
/// klinik, dan mencabut akses klinik yang sudah terhubung.
///
/// Pasangan fitur K6 di dashboard web klinik: petugas memasukkan kode
/// undangan pasien, lalu pasien menyetujuinya di sini.
class PatientClinicPage extends StatelessWidget {
  const PatientClinicPage({super.key, this.service});

  /// Diisi saat tes; biasanya null (memakai [clinicLinks]).
  final ClinicLinkService? service;

  @override
  Widget build(BuildContext context) {
    final links = service ?? clinicLinks;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Klinik saya')),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: links,
            builder: (context, _) {
              final waiting = links.waiting;
              final linked = links.linked;
              return RefreshIndicator(
                onRefresh: links.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  children: [
                    const Text(
                      'Klinik atau rumah sakit yang ikut memantau obat dan kesehatanmu.',
                      style: TextStyle(fontSize: 15, color: AppColors.textSoft, height: 1.4),
                    ),
                    if (links.loadError != null) ErrorBox(links.loadError!),
                    if (!links.loaded && links.loadError == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (links.loaded) ...[
                      if (waiting.isNotEmpty) ...[
                        const SectionTitle('Permintaan dari klinik'),
                        for (final link in waiting) _RequestCard(link: link, service: links),
                      ],
                      const SectionTitle('Klinik terhubung'),
                      if (linked.isEmpty)
                        const EmptyCard(
                          icon: Icons.local_hospital_outlined,
                          text: 'Belum ada klinik yang terhubung. Berikan kode undanganmu '
                              '(tab Keluarga) ke petugas klinik saat mendaftar.',
                        )
                      else
                        for (final link in linked) _LinkedCard(link: link, service: links),
                    ],
                    const SizedBox(height: 20),
                    const InfoNote(
                      icon: Icons.lock_outline_rounded,
                      text: 'Klinik hanya bisa melihat obat, catatan kesehatan, dan jadwal '
                          'kontrolmu setelah kamu setujui. Klinik tidak bisa mengubah obat atau '
                          'dosis, dan kamu bisa mencabut aksesnya kapan saja.',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Nama dan alamat klinik.
class _ClinicTitle extends StatelessWidget {
  const _ClinicTitle({required this.link, required this.subtitle});

  final ClinicLink link;
  final Widget subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SoftIcon(Icons.local_hospital_rounded, color: AppColors.blue, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(link.clinicName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              if (link.clinicAddress.isNotEmpty)
                Text(link.clinicAddress, style: const TextStyle(fontSize: 13, color: AppColors.textSoft)),
              const SizedBox(height: 4),
              subtitle,
            ],
          ),
        ),
      ],
    );
  }
}

/// Permintaan klinik yang menunggu persetujuan pasien.
class _RequestCard extends StatefulWidget {
  const _RequestCard({required this.link, required this.service});

  final ClinicLink link;
  final ClinicLinkService service;

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool busy = false;

  Future<void> run(Future<String?> Function() action, String success) async {
    setState(() => busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() => busy = false);
    showMessage(context, error ?? success);
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          children: [
            _ClinicTitle(
              link: link,
              subtitle: Text(
                'Ingin ikut memantau kesehatanmu · diminta ${formatShortDate(link.requestedAt)}',
                style: const TextStyle(fontSize: 13, color: AppColors.textSoft),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => run(
                              () => widget.service.remove(link),
                              'Permintaan ${link.clinicName} ditolak.',
                            ),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: busy
                        ? null
                        : () => run(
                              () => widget.service.approve(link),
                              '${link.clinicName} sekarang bisa melihat datamu.',
                            ),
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

/// Klinik yang sudah disetujui.
class _LinkedCard extends StatelessWidget {
  const _LinkedCard({required this.link, required this.service});

  final ClinicLink link;
  final ClinicLinkService service;

  Future<void> revoke(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Cabut akses klinik?',
      message: '${link.clinicName} tidak akan bisa melihat data kesehatanmu lagi. '
          'Untuk terhubung lagi, klinik perlu kode undanganmu dan persetujuanmu.',
      confirmLabel: 'Cabut akses',
    );
    if (!ok) return;
    final error = await service.remove(link);
    if (context.mounted) showMessage(context, error ?? 'Akses ${link.clinicName} dicabut.');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Expanded(
              child: _ClinicTitle(
                link: link,
                subtitle: const StatusChip(
                  'Bisa melihat datamu',
                  color: AppColors.green,
                  icon: Icons.verified_rounded,
                ),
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

/// Pintasan ke "Klinik saya" di tab Keluarga, dengan jumlah permintaan baru.
class ClinicShortcutCard extends StatelessWidget {
  const ClinicShortcutCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: clinicLinks,
      builder: (context, _) {
        final waiting = clinicLinks.waiting.length;
        final linked = clinicLinks.linked;
        final subtitle = waiting > 0
            ? '$waiting permintaan menunggu persetujuanmu'
            : linked.isNotEmpty
                ? 'Terhubung dengan ${linked.map((link) => link.clinicName).join(', ')}'
                : 'Belum ada klinik yang terhubung';

        return AppCard(
          onTap: () => openPatientClinics(context),
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              const SoftIcon(Icons.local_hospital_rounded, color: AppColors.blue, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Klinik saya', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: waiting > 0 ? AppColors.primary : AppColors.textSoft,
                        fontWeight: waiting > 0 ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (waiting > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    '$waiting',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textSoft),
            ],
          ),
        );
      },
    );
  }
}
