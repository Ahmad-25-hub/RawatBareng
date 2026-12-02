import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/health_record.dart';
import '../../services/health_record_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';
import 'record_form_screen.dart';

void openHealthRecords(BuildContext context, AppUser patient, {bool readOnly = false}) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => HealthRecordsPage(patient: patient, readOnly: readOnly)),
  );
}

/// Halaman catatan kesehatan (fitur D7).
/// Pasien bisa mencatat. Keluarga hanya melihat ([readOnly]).
class HealthRecordsPage extends StatefulWidget {
  const HealthRecordsPage({super.key, required this.patient, this.readOnly = false});

  final AppUser patient;
  final bool readOnly;

  @override
  State<HealthRecordsPage> createState() => _HealthRecordsPageState();
}

class _HealthRecordsPageState extends State<HealthRecordsPage> {
  RecordType? filter; // null = semua jenis

  @override
  Widget build(BuildContext context) {
    final patient = widget.patient;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Catatan Kesehatan')),
      floatingActionButton: widget.readOnly
          ? null
          : FloatingActionButton.extended(
              onPressed: () => openRecordForm(context, patient),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Catat'),
            ),
      body: PageBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: healthRecords,
            builder: (context, _) {
              final shown = healthRecords.recordsOf(patient.id, type: filter);

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  if (widget.readOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Catatan kesehatan ${patient.shortName}',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 15),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: HealthStatTile(
                          type: RecordType.tensi,
                          record: healthRecords.latestOf(patient.id, RecordType.tensi),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: HealthStatTile(
                          type: RecordType.gulaDarah,
                          record: healthRecords.latestOf(patient.id, RecordType.gulaDarah),
                        ),
                      ),
                    ],
                  ),
                  const SectionTitle('Grafik tensi'),
                  BloodPressureChart(records: healthRecords.recordsOf(patient.id, type: RecordType.tensi)),
                  const SectionTitle('Riwayat catatan'),
                  _FilterChips(selected: filter, onChanged: (type) => setState(() => filter = type)),
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: EmptyCard(icon: Icons.note_alt_outlined, text: 'Belum ada catatan.'),
                    )
                  else
                    ..._groupByDay(shown),
                  const SizedBox(height: 20),
                  const InfoNote(
                    icon: Icons.info_outline_rounded,
                    text: 'Label Normal/Tinggi/Rendah hanya panduan umum. '
                        'Ikuti target yang diberikan dokter.',
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Menyisipkan judul hari ("Hari ini", "Kemarin", ...) di antara catatan.
  List<Widget> _groupByDay(List<HealthRecord> records) {
    final widgets = <Widget>[];
    String? lastDay;
    for (final record in records) {
      final day = dayLabel(record.time);
      if (day != lastDay) {
        widgets.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Text(day, style: const TextStyle(color: AppColors.textSoft, fontWeight: FontWeight.w700)),
        ));
        lastDay = day;
      }
      widgets.add(_RecordTile(patient: widget.patient, record: record, readOnly: widget.readOnly));
    }
    return widgets;
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.selected, required this.onChanged});

  final RecordType? selected;
  final ValueChanged<RecordType?> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(RecordType?, String)>[
      (null, 'Semua'),
      (RecordType.tensi, 'Tensi'),
      (RecordType.gulaDarah, 'Gula darah'),
      (RecordType.keluhan, 'Keluhan'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (type, label) in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => onChanged(type),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                    color: type == selected ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: type == selected ? Colors.white : AppColors.textSoft,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.patient, required this.record, required this.readOnly});

  final AppUser patient;
  final HealthRecord record;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = recordStyle(record.type);
    final isComplaint = record.type == RecordType.keluhan;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: readOnly ? null : () => openRecordForm(context, patient, record),
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIcon(icon, color: color, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(color: AppColors.textSoft, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        formatTime(record.time),
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 12.5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  if (isComplaint)
                    Text(record.note, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.4))
                  else ...[
                    Row(
                      children: [
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: record.valueText,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                            TextSpan(
                              text: ' ${record.unit}',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft),
                            ),
                          ]),
                        ),
                        const Spacer(),
                        if (record.level != null) LevelChip(record.level!),
                      ],
                    ),
                    if (record.note.isNotEmpty)
                      Text(record.note, style: const TextStyle(color: AppColors.textSoft, fontSize: 13)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
