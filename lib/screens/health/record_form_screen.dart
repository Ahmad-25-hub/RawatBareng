import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_user.dart';
import '../../models/health_record.dart';
import '../../services/health_record_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/health_widgets.dart';

/// Membuka form. Isi [record] untuk mengubah catatan yang sudah ada.
void openRecordForm(BuildContext context, AppUser patient, [HealthRecord? record]) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => RecordFormScreen(patient: patient, record: record)),
  );
}

/// Form catat tensi, gula darah, atau keluhan.
class RecordFormScreen extends StatefulWidget {
  const RecordFormScreen({super.key, required this.patient, this.record});

  final AppUser patient;
  final HealthRecord? record; // null = catatan baru

  @override
  State<RecordFormScreen> createState() => _RecordFormScreenState();
}

class _RecordFormScreenState extends State<RecordFormScreen> {
  late RecordType type = widget.record?.type ?? RecordType.tensi;
  late DateTime time = widget.record?.time ?? DateTime.now();
  late final systolicController = TextEditingController(text: widget.record?.systolic?.toString());
  late final diastolicController = TextEditingController(text: widget.record?.diastolic?.toString());
  late final sugarController = TextEditingController(text: widget.record?.sugar?.toString());
  late final noteController = TextEditingController(text: widget.record?.note);
  String? error;

  bool get isEdit => widget.record != null;

  int? numberFrom(TextEditingController controller) => int.tryParse(controller.text.trim());

  /// Mengembalikan pesan kesalahan, atau null jika isian sudah benar.
  String? validate() {
    switch (type) {
      case RecordType.tensi:
        final systolic = numberFrom(systolicController);
        final diastolic = numberFrom(diastolicController);
        if (systolic == null || diastolic == null) return 'Isi angka tensi atas dan bawah';
        if (systolic < 50 || systolic > 260 || diastolic < 30 || diastolic > 160) {
          return 'Angka tensi sepertinya kurang tepat. Coba periksa lagi.';
        }
        if (systolic <= diastolic) return 'Angka atas harus lebih besar dari angka bawah';
      case RecordType.gulaDarah:
        final sugar = numberFrom(sugarController);
        if (sugar == null) return 'Isi angka gula darah';
        if (sugar < 20 || sugar > 600) return 'Angka gula darah sepertinya kurang tepat. Coba periksa lagi.';
      case RecordType.keluhan:
        if (noteController.text.trim().isEmpty) return 'Tulis keluhan yang dirasakan';
    }
    return null;
  }

  Future<void> save() async {
    final message = validate();
    if (message != null) {
      setState(() => error = message);
      return;
    }

    await healthRecords.save(HealthRecord(
      id: widget.record?.id ?? newId(),
      patientId: widget.patient.id,
      type: type,
      time: time,
      // Hanya simpan angka yang sesuai jenis catatan
      systolic: type == RecordType.tensi ? numberFrom(systolicController) : null,
      diastolic: type == RecordType.tensi ? numberFrom(diastolicController) : null,
      sugar: type == RecordType.gulaDarah ? numberFrom(sugarController) : null,
      note: noteController.text.trim(),
    ));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Catatan tersimpan 💜')));
  }

  Future<void> delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus catatan ini?',
      message: 'Catatan akan dihapus permanen.',
      confirmLabel: 'Hapus',
    );
    if (!ok) return;
    await healthRecords.delete(widget.record!);
    if (mounted) Navigator.pop(context);
  }

  /// Pilih tanggal lalu jam pencatatan.
  Future<void> pickTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: time,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      helpText: 'Tanggal pencatatan',
    );
    if (date == null || !mounted) return;
    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time),
      helpText: 'Jam pencatatan',
    );
    if (clock == null) return;
    setState(() => time = DateTime(date.year, date.month, date.day, clock.hour, clock.minute));
  }

  @override
  void dispose() {
    systolicController.dispose();
    diastolicController.dispose();
    sugarController.dispose();
    noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isComplaint = type == RecordType.keluhan;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(isEdit ? 'Ubah Catatan' : 'Catat Kesehatan'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Hapus',
              onPressed: delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: PageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const FieldLabel('Apa yang ingin dicatat?'),
              Row(
                children: [
                  for (final option in RecordType.values) ...[
                    if (option != RecordType.values.first) const SizedBox(width: 10),
                    Expanded(
                      child: _TypeCard(
                        type: option,
                        selected: option == type,
                        onTap: () => setState(() {
                          type = option;
                          error = null;
                        }),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 24),
              if (type == RecordType.tensi) ...[
                const FieldLabel('Tekanan darah (mmHg)'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _NumberField(controller: systolicController, hint: '120', helper: 'Angka atas')),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: Text('/', style: TextStyle(fontSize: 28, color: AppColors.textSoft)),
                    ),
                    Expanded(child: _NumberField(controller: diastolicController, hint: '80', helper: 'Angka bawah')),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              if (type == RecordType.gulaDarah) ...[
                const FieldLabel('Gula darah (mg/dL)'),
                _NumberField(controller: sugarController, hint: '110', helper: 'Lihat angka di alat cek gula'),
                const SizedBox(height: 16),
              ],
              FieldLabel(isComplaint ? 'Keluhan yang dirasakan' : 'Catatan (opsional)'),
              TextField(
                controller: noteController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: isComplaint
                      ? 'Contoh: pusing sejak bangun tidur'
                      : type == RecordType.gulaDarah
                          ? 'Contoh: gula darah puasa'
                          : 'Contoh: diukur setelah sarapan',
                ),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Waktu'),
              PickerField(
                icon: Icons.schedule_rounded,
                text: '${dayLabel(time)}, ${formatTime(time)}',
                onTap: pickTime,
              ),
              if (error != null) ErrorBox(error!),
              const SizedBox(height: 24),
              FilledButton(onPressed: save, child: const Text('Simpan catatan')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu pilihan jenis catatan.
class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.type, required this.selected, required this.onTap});

  final RecordType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = recordStyle(type);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : AppColors.border, width: 2),
        ),
        child: Column(
          children: [
            SoftIcon(icon, color: color, size: 42),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// Kolom angka besar, hanya menerima digit.
class _NumberField extends StatelessWidget {
  const _NumberField({required this.controller, required this.hint, required this.helper});

  final TextEditingController controller;
  final String hint;
  final String helper;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 3,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
      decoration: InputDecoration(hintText: hint, helperText: helper, counterText: ''),
    );
  }
}
