import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/dose_record.dart';
import '../../services/dose_log_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';

void openDoseHistory(BuildContext context, AppUser patient) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => DoseHistoryPage(patient: patient)),
  );
}

/// Riwayat catat minum (fitur D4). Hanya untuk dibaca.
class DoseHistoryPage extends StatelessWidget {
  const DoseHistoryPage({super.key, required this.patient, this.service});

  final AppUser patient;
  final DoseLogService? service;

  @override
  Widget build(BuildContext context) {
    final log = service ?? doseLogs;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Riwayat Minum Obat')),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: log,
            builder: (context, _) {
              final records = log.recordsOf(patient.id);
              final week = log.adherenceOf(patient.id);
              final byDay = <DateTime, List<DoseRecord>>{};
              for (final record in records) {
                byDay
                    .putIfAbsent(dateOnly(record.scheduledAt), () => [])
                    .add(record);
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kepatuhan 7 hari: ${week.percentLabel}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${week.taken} diminum · ${week.skipped} dilewati · '
                          '${week.missed} terlewat',
                          style: const TextStyle(color: AppColors.textSoft),
                        ),
                      ],
                    ),
                  ),
                  if (records.isEmpty) ...[
                    const SizedBox(height: 16),
                    const EmptyCard(
                      icon: Icons.fact_check_outlined,
                      text: 'Belum ada catatan minum obat.',
                    ),
                  ],
                  for (final entry in byDay.entries) ...[
                    SectionTitle(dayLabel(entry.key)),
                    for (final record in entry.value) _RecordTile(record),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile(this.record);

  final DoseRecord record;

  String get _detail {
    final at = _stamp(record.recordedAt);
    return switch (record.status) {
      DoseStatus.sudah => 'Diminum $at',
      DoseStatus.ditunda => 'Ditunda sampai ${_stamp(record.postponedUntil!)}',
      DoseStatus.dilewati => 'Dilewati $at',
      DoseStatus.terlewat => 'Tidak dijawab, ditandai $at',
      DoseStatus.belum => '',
    };
  }

  /// Jam saja jika masih hari yang sama dengan jadwal, selain itu + tanggal.
  String _stamp(DateTime time) => dateOnly(time) == dateOnly(record.scheduledAt)
      ? 'pukul ${formatTime(time)}'
      : '${formatShortDate(time)}, ${formatTime(time)}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Text(
              formatTime(record.scheduledAt),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.displayName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _detail,
                    style: const TextStyle(
                      color: AppColors.textSoft,
                      fontSize: 13,
                    ),
                  ),
                  if (record.note.isNotEmpty)
                    Text(record.note, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            DoseStatusChip(record.status),
          ],
        ),
      ),
    );
  }
}
