import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/control_visit.dart';
import '../../services/control_service.dart';
import '../../utils.dart';
import '../../widgets/common.dart';

/// Membuka form. Isi [visit] untuk mengubah jadwal yang sudah ada.
void openControlForm(BuildContext context, AppUser patient, [ControlVisit? visit]) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ControlFormScreen(patient: patient, visit: visit)),
  );
}

/// Form tambah / ubah jadwal kontrol.
class ControlFormScreen extends StatefulWidget {
  const ControlFormScreen({super.key, required this.patient, this.visit});

  final AppUser patient;
  final ControlVisit? visit; // null = jadwal baru

  @override
  State<ControlFormScreen> createState() => _ControlFormScreenState();
}

class _ControlFormScreenState extends State<ControlFormScreen> {
  late DateTime? date = widget.visit?.date;
  late final placeController = TextEditingController(text: widget.visit?.place);
  late final doctorController = TextEditingController(text: widget.visit?.doctor);
  late final noteController = TextEditingController(text: widget.visit?.note);
  String? error;

  bool get isEdit => widget.visit != null;

  Future<void> pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: date ?? now.add(const Duration(days: 7)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      helpText: 'Pilih tanggal kontrol',
    );
    if (picked != null) {
      setState(() {
        date = picked;
        error = null;
      });
    }
  }

  Future<void> save() async {
    if (date == null) {
      setState(() => error = 'Pilih tanggal kontrol dulu');
      return;
    }
    if (placeController.text.trim().isEmpty) {
      setState(() => error = 'Tempat kontrol wajib diisi');
      return;
    }

    final failed = await controls.save(ControlVisit(
      id: widget.visit?.id ?? newId(),
      patientId: widget.patient.id,
      date: date!,
      place: placeController.text.trim(),
      doctor: doctorController.text.trim(),
      note: noteController.text.trim(),
      referralReady: widget.visit?.referralReady ?? false,
      done: widget.visit?.done ?? false,
      // Jadwal dari klinik tetap tercatat milik klinik itu.
      clinicId: widget.visit?.clinicId,
      clinicName: widget.visit?.clinicName,
    ));
    if (!mounted) return;
    if (failed != null) {
      setState(() => error = failed);
      return;
    }
    Navigator.pop(context);
  }

  Future<void> delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus jadwal ini?',
      message: 'Jadwal kontrol akan dihapus permanen.',
      confirmLabel: 'Hapus',
    );
    if (!ok) return;
    final failed = await controls.delete(widget.visit!);
    if (!mounted) return;
    if (failed != null) {
      setState(() => error = failed);
      return;
    }
    Navigator.pop(context);
  }

  @override
  void dispose() {
    placeController.dispose();
    doctorController.dispose();
    noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(isEdit ? 'Ubah Jadwal' : 'Tambah Jadwal'),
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
              const FieldLabel('Tanggal kontrol'),
              PickerField(
                icon: Icons.calendar_month_rounded,
                text: date == null ? 'Pilih tanggal' : formatDate(date!),
                onTap: pickDate,
              ),
              const SizedBox(height: 16),
              const FieldLabel('Tempat'),
              TextField(
                controller: placeController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Contoh: RSUD Kota',
                  prefixIcon: Icon(Icons.local_hospital_outlined),
                ),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Poli atau dokter (opsional)'),
              TextField(
                controller: doctorController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Contoh: Poli Penyakit Dalam',
                  prefixIcon: Icon(Icons.medical_services_outlined),
                ),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Catatan (opsional)'),
              TextField(
                controller: noteController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Contoh: bawa buku kontrol dan hasil lab',
                ),
              ),
              if (error != null) ErrorBox(error!),
              const SizedBox(height: 24),
              FilledButton(onPressed: save, child: const Text('Simpan jadwal')),
            ],
          ),
        ),
      ),
    );
  }
}
