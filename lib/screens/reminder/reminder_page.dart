import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/medication_reminder.dart';
import '../../services/medication_reminder_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';

void openReminderPage(
  BuildContext context,
  AppUser patient, {
  MedicationReminderService? reminderService,
}) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          ReminderPage(patient: patient, reminderService: reminderService),
    ),
  );
}

/// Halaman pengingat obat (fitur D3).
///
/// Halaman ini tidak mencatat dosis. Tujuannya hanya memperlihatkan status
/// notifikasi dan pengingat apa saja yang sudah dijadwalkan.
class ReminderPage extends StatefulWidget {
  const ReminderPage({super.key, required this.patient, this.reminderService});

  final AppUser patient;
  final MedicationReminderService? reminderService;

  @override
  State<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends State<ReminderPage> {
  MedicationReminderService get _service =>
      widget.reminderService ?? medicationReminders;

  Future<void> _requestPermission() async {
    final granted = await _service.requestPermissions();
    if (!mounted) return;
    showMessage(
      context,
      granted
          ? 'Izin notifikasi diberikan. Pengingat sudah dijadwalkan ulang.'
          : 'Izin notifikasi belum diberikan. Fitur dasar tetap bisa dipakai.',
    );
  }

  Future<void> _resync() async {
    final result = await _service.syncAll();
    if (!mounted) return;
    showMessage(
      context,
      result.supported
          ? '${result.scheduledCount} notifikasi pengingat dijadwalkan.'
          : result.message ?? 'Penjadwalan notifikasi tidak didukung.',
    );
  }

  Future<void> _cancelAll() async {
    final ok = await confirmDialog(
      context,
      title: 'Matikan semua pengingat?',
      message: 'Pengingat obat akan dibatalkan sampai dijadwalkan ulang.',
      confirmLabel: 'Matikan',
    );
    if (!ok) return;
    await _service.cancelAll();
    if (!mounted) return;
    showMessage(context, 'Semua pengingat obat dibatalkan.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Pengingat Obat')),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: _service,
            builder: (context, _) {
              final upcoming = _service.upcomingFor(widget.patient.id);

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  _StatusCard(
                    service: _service,
                    onRequestPermission: _requestPermission,
                    onResync: _resync,
                  ),
                  const SizedBox(height: 12),
                  const InfoNote(
                    icon: Icons.alarm_rounded,
                    text:
                        'Setiap dosis mendapat satu notifikasi pada jam minum '
                        'dan satu pengingat kedua 30 menit kemudian. Pengingat '
                        'berhenti setelah tanggal selesai obat atau ketika jadwal '
                        'dihapus.',
                  ),
                  SectionTitle(
                    'Pengingat terjadwal',
                    action: upcoming.isEmpty ? null : 'Batalkan semua',
                    onAction: upcoming.isEmpty ? null : _cancelAll,
                  ),
                  if (upcoming.isEmpty)
                    const EmptyCard(
                      icon: Icons.notifications_off_rounded,
                      text:
                          'Belum ada pengingat terjadwal. Pastikan jadwal obat '
                          'sudah dibuat dan izin notifikasi diberikan.',
                    )
                  else
                    for (final reminder in upcoming.take(20))
                      _ReminderTile(reminder: reminder),
                  if (upcoming.length > 20)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Masih ada ${upcoming.length - 20} pengingat lain. '
                        'Pengingat disusun ulang otomatis saat aplikasi dibuka.',
                        style: const TextStyle(
                          color: AppColors.textSoft,
                          fontSize: 12,
                        ),
                      ),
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

/// Kartu status izin notifikasi dan tombol aksi.
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.service,
    required this.onRequestPermission,
    required this.onResync,
  });

  final MedicationReminderService service;
  final VoidCallback onRequestPermission;
  final VoidCallback onResync;

  @override
  Widget build(BuildContext context) {
    final supported = service.isSupported;
    final granted = service.permissionGranted;

    final (color, icon, title, message) = !supported
        ? (
            AppColors.orange,
            Icons.public_off_rounded,
            'Belum didukung di perangkat ini',
            'Penjadwalan notifikasi otomatis saat ini hanya tersedia di '
                'Android dan iOS. Di web, fitur dasar tetap berjalan tetapi '
                'pengingat tidak bisa dijadwalkan.',
          )
        : granted == false
        ? (
            AppColors.red,
            Icons.notifications_off_rounded,
            'Izin notifikasi belum diberikan',
            'Tanpa izin, pengingat tidak akan muncul. Kamu bisa memberikan '
                'izin lewat tombol di bawah.',
          )
        : granted == true
        ? (
            AppColors.green,
            Icons.notifications_active_rounded,
            'Notifikasi aktif',
            'Pengingat obat akan muncul pada jam minum dan diulang '
                '30 menit kemudian jika belum direspons.',
          )
        : (
            AppColors.primary,
            Icons.notifications_none_rounded,
            'Izin notifikasi belum diminta',
            'Minta izin agar pengingat obat bisa muncul walaupun '
                'aplikasi sedang ditutup.',
          );

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIcon(icon, color: color, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(color: AppColors.textSoft, height: 1.45),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (supported)
                FilledButton.icon(
                  onPressed: onRequestPermission,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(Icons.notifications_active_rounded),
                  label: Text(
                    granted == true ? 'Perbarui izin' : 'Izinkan notifikasi',
                  ),
                ),
              if (supported)
                OutlinedButton.icon(
                  onPressed: onResync,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Jadwalkan ulang'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReminderTile extends StatelessWidget {
  const _ReminderTile({required this.reminder});

  final ScheduledReminder reminder;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 62,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    shortDay(reminder.scheduledAt).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  Text(
                    formatTime(reminder.scheduledAt),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${reminder.medicineName} ${reminder.strength}'.trim(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${reminder.doseAmount} ${reminder.doseUnit} · '
                    '${dayLabel(reminder.scheduledAt)}',
                    style: const TextStyle(
                      color: AppColors.textSoft,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const StatusChip(
                    'Pengingat kedua +30 menit',
                    color: AppColors.orange,
                    icon: Icons.replay_rounded,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
