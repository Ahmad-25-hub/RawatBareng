import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_user.dart';
import '../../models/label_scan.dart';
import '../../models/medication_schedule.dart';
import '../../services/medication_schedule_service.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/common.dart';
import '../../widgets/scan_widgets.dart';
import 'label_scan_flow.dart';

/// Membuka formulir. Isi [schedule] untuk mengubah jadwal yang sudah ada.
/// Pesan hasil (misalnya "Jadwal disimpan") ditampilkan setelah kembali.
Future<void> openMedicationForm(
  BuildContext context,
  AppUser patient, {
  MedicationSchedule? schedule,
  MedicationScheduleService? scheduleService,
  MedicineStockService? stockService,
}) async {
  final message = await Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (_) => MedicationFormScreen(
        patient: patient,
        schedule: schedule,
        scheduleService: scheduleService,
        stockService: stockService,
      ),
    ),
  );
  if (context.mounted && message != null) showMessage(context, message);
}

/// Pilihan cepat jumlah minum per hari beserta jam bawaannya.
const _frequencyPresets = {
  1: [MedicationTime(7, 0)],
  2: [MedicationTime(7, 0), MedicationTime(19, 0)],
  3: [MedicationTime(7, 0), MedicationTime(13, 0), MedicationTime(19, 0)],
};

const _units = ['tablet', 'kapsul', 'sendok', 'ml', 'tetes', 'sachet'];

/// Pilihan cepat lama minum obat (dalam hari).
const _durations = {'7 hari': 7, '1 bulan': 30, '3 bulan': 90};

/// Kolom formulir yang bisa bertanda kuning setelah pindai etiket (AI-1).
const _checkLabels = {
  'name': 'nama obat',
  'strength': 'kekuatan obat',
  'dose': 'sekali minum',
  'times': 'jam minum',
  'meal': 'aturan minum',
  'end': 'tanggal selesai',
  'stock': 'jumlah obat',
};

/// Form tambah / ubah jadwal obat (fitur D2).
///
/// Isinya sesuai konsep: nama obat, dosis, jam minum, sebelum/sesudah makan,
/// tanggal mulai dan selesai. Saat menambah obat baru, pasien juga bisa
/// langsung mengisi jumlah obat yang dimiliki (diteruskan ke stok D5).
class MedicationFormScreen extends StatefulWidget {
  const MedicationFormScreen({
    super.key,
    required this.patient,
    this.schedule,
    this.scheduleService,
    this.stockService,
    this.labelScanner,
  });

  final AppUser patient;

  /// null = jadwal baru.
  final MedicationSchedule? schedule;

  /// Bisa diisi saat widget test agar tidak memakai service global.
  final MedicationScheduleService? scheduleService;
  final MedicineStockService? stockService;

  /// Alur pindai etiket (AI-1). Bisa diganti saat widget test.
  final LabelScanner? labelScanner;

  @override
  State<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends State<MedicationFormScreen> {
  MedicationScheduleService get _schedules =>
      widget.scheduleService ?? medicationSchedules;
  MedicineStockService get _stocks => widget.stockService ?? medicineStocks;

  bool get isEdit => widget.schedule != null;

  late final nameController = TextEditingController(
    text: widget.schedule?.medicineName,
  );
  late final strengthController = TextEditingController(
    text: widget.schedule?.strength,
  );
  late final noteController = TextEditingController(text: widget.schedule?.note);
  final stockController = TextEditingController();

  late int doseAmount = widget.schedule?.doseAmount ?? 1;
  late String unit = widget.schedule?.doseUnit ?? 'tablet';
  late List<MedicationTime> times = List.of(
    widget.schedule?.uniqueTimes ?? _frequencyPresets[1]!,
  );
  late MealTiming meal =
      widget.schedule?.mealTiming ?? MealTiming.sesudahMakan;
  late DateTime startDate =
      widget.schedule?.startDate ?? dateOnly(DateTime.now());
  late DateTime endDate =
      widget.schedule?.endDate ?? startDate.add(const Duration(days: 29));

  String? error;
  bool saving = false;

  /// Hasil pindai etiket (AI-1) yang mengisi formulir ini, kalau ada.
  ScanOutcome? scan;

  /// Kolom hasil pindai yang perlu diperiksa (lihat [_checkLabels]). Tanda
  /// kuning hilang setelah pengguna mengubah kolomnya.
  Set<String> needsCheck = {};

  int get durationDays => endDate.difference(startDate).inDays + 1;

  @override
  void dispose() {
    nameController.dispose();
    strengthController.dispose();
    noteController.dispose();
    stockController.dispose();
    super.dispose();
  }

  // ---------------- Pindai etiket (AI-1) ----------------

  Future<void> scanLabel() async {
    final outcome = await (widget.labelScanner ?? scanMedicineLabel)(context);
    if (outcome == null || !mounted) return;
    applyScan(outcome);
  }

  /// Mengisi formulir dari hasil pindai. Tidak menyimpan apa pun: pengguna
  /// tetap harus memeriksa lalu menekan Simpan.
  void applyScan(ScanOutcome outcome) {
    final found = outcome.medicine;
    final unclear = found.fieldsToCheck;
    final days = found.coveredDays;
    final fractionDose = found.dosePerTake != null && found.wholeDose == null;

    setState(() {
      scan = outcome;
      nameController.text = found.formName;
      strengthController.text = found.strength ?? '';
      doseAmount = found.wholeDose ?? 1;
      unit = found.formUnit ?? 'tablet';
      times = found.suggestedTimes.isEmpty
          ? List.of(_frequencyPresets[1]!)
          : ({
              for (final time in found.suggestedTimes) time.minutesOfDay: time,
            }.values.toList()..sort());
      meal = found.mealTiming ?? MealTiming.sesudahMakan;
      stockController.text = found.quantity?.toString() ?? '';
      endDate = startDate.add(Duration(days: (days ?? 30) - 1));
      if (fractionDose && noteController.text.trim().isEmpty) {
        noteController.text =
            'Etiket: sekali minum ${found.doseText} ${found.formUnit ?? unit}.';
      }
      needsCheck = {
        if (unclear.contains(ScanField.name)) 'name',
        if (unclear.contains(ScanField.strength)) 'strength',
        if (found.wholeDose == null ||
            unclear.contains(ScanField.dose) ||
            unclear.contains(ScanField.unit))
          'dose',
        if (found.suggestedTimes.isEmpty ||
            unclear.contains(ScanField.frequency) ||
            unclear.contains(ScanField.timeOfDay) ||
            unclear.contains(ScanField.times))
          'times',
        if (found.mealTiming == null || unclear.contains(ScanField.meal))
          'meal',
        // Tanggal selesai dihitung dari jumlah obat, jadi selalu dicek.
        if (days != null) 'end',
        if (unclear.contains(ScanField.quantity)) 'stock',
      };
      error = null;
    });
  }

  /// Tanda kuning hilang setelah pengguna mengubah kolomnya.
  void _checked(String field) {
    if (needsCheck.contains(field)) setState(() => needsCheck.remove(field));
  }

  String get _endDateHint {
    final found = scan?.medicine;
    if (found == null || found.coveredDays == null) return '';
    return 'Dihitung dari jumlah obat: ${found.quantity} $unit cukup untuk '
        '${found.coveredDays} hari. Periksa lagi.';
  }

  String get _doseHint {
    final found = scan?.medicine;
    if (found?.dosePerTake != null && found?.wholeDose == null) {
      return 'Etiket menulis ${found!.doseText} ${found.formUnit ?? unit}. Formulir '
          'hanya menerima angka bulat; aturannya ditulis di catatan.';
    }
    return 'Kurang jelas di etiket. Periksa lagi.';
  }

  // ---------------- Jam minum ----------------

  Future<MedicationTime?> _pickTime(MedicationTime initial) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
      helpText: 'Pilih jam minum',
    );
    if (picked == null) return null;
    return MedicationTime(picked.hour, picked.minute);
  }

  bool _isUsed(MedicationTime time, {int? exceptIndex}) => [
    for (var i = 0; i < times.length; i++)
      if (i != exceptIndex) times[i].minutesOfDay,
  ].contains(time.minutesOfDay);

  Future<void> editTime(int index) async {
    final picked = await _pickTime(times[index]);
    if (picked == null || !mounted) return;
    if (_isUsed(picked, exceptIndex: index)) {
      showMessage(context, 'Jam ${picked.label} sudah ada');
      return;
    }
    setState(() {
      times[index] = picked;
      times.sort();
      needsCheck.remove('times');
      error = null;
    });
  }

  Future<void> addTime() async {
    // Usulan jam berikutnya: 6 jam setelah jam terakhir.
    final last = times.isEmpty ? const MedicationTime(1, 0) : times.last;
    final suggestion = MedicationTime((last.hour + 6) % 24, last.minute);
    final picked = await _pickTime(suggestion);
    if (picked == null || !mounted) return;
    if (_isUsed(picked)) {
      showMessage(context, 'Jam ${picked.label} sudah ada');
      return;
    }
    setState(() {
      times = [...times, picked]..sort();
      needsCheck.remove('times');
      error = null;
    });
  }

  void removeTime(int index) => setState(() {
    times.removeAt(index);
    needsCheck.remove('times');
  });

  void applyFrequency(int perDay) => setState(() {
    times = List.of(_frequencyPresets[perDay]!);
    needsCheck.remove('times');
    error = null;
  });

  // ---------------- Tanggal ----------------

  Future<DateTime?> _pickDate(DateTime initial, String help) {
    final today = dateOnly(DateTime.now());
    final first = [
      DateTime(today.year - 1),
      dateOnly(initial),
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    final last = [
      DateTime(today.year + 5),
      dateOnly(initial),
    ].reduce((a, b) => a.isAfter(b) ? a : b);
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: help,
    );
  }

  Future<void> pickStartDate() async {
    final picked = await _pickDate(startDate, 'Tanggal mulai minum');
    if (picked == null) return;
    setState(() {
      // Lama minum dipertahankan, jadi tanggal selesai ikut bergeser.
      final duration = endDate.difference(startDate);
      startDate = dateOnly(picked);
      endDate = startDate.add(duration);
      needsCheck.remove('end');
      error = null;
    });
  }

  Future<void> pickEndDate() async {
    final picked = await _pickDate(endDate, 'Tanggal terakhir minum');
    if (picked == null) return;
    setState(() {
      endDate = dateOnly(picked);
      needsCheck.remove('end');
      error = null;
    });
  }

  void applyDuration(int days) => setState(() {
    endDate = startDate.add(Duration(days: days - 1));
    needsCheck.remove('end');
    error = null;
  });

  // ---------------- Simpan / hapus ----------------

  Future<void> save() async {
    final patientId = widget.patient.id;
    final draft = MedicationSchedule(
      id: widget.schedule?.id ?? newId(),
      patientId: patientId,
      medicineId: widget.schedule?.medicineId ?? '',
      medicineName: nameController.text.trim(),
      strength: strengthController.text.trim(),
      doseAmount: doseAmount,
      doseUnit: unit,
      times: times,
      startDate: startDate,
      endDate: endDate,
      instruction: meal.instruction,
      note: noteController.text.trim(),
    );

    final invalid = MedicationScheduleService.validate(draft);
    if (invalid != null) {
      setState(() => error = invalid);
      return;
    }

    // Hasil pindai etiket wajib dikonfirmasi pengguna (AI-1).
    if (needsCheck.isNotEmpty) {
      final fields = [
        for (final MapEntry(:key, :value) in _checkLabels.entries)
          if (needsCheck.contains(key)) value,
      ];
      final confirmed = await confirmDialog(
        context,
        title: 'Kolom kuning sudah benar?',
        message:
            'Kolom ${fields.join(', ')} masih bertanda kuning. Cocokkan '
            'dengan etiket atau tanyakan ke apoteker sebelum menyimpan.',
        confirmLabel: 'Sudah benar, simpan',
        danger: false,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() {
      saving = true;
      error = null;
    });

    // Hubungkan ke stok (D5): obat yang sama memakai ID obat yang sama.
    final medicineId = _schedules.resolveMedicineId(
      patientId: patientId,
      medicineName: draft.medicineName,
      strength: draft.strength,
      currentId: widget.schedule?.medicineId,
      knownMedicines: [
        for (final stock in _stocks.stocksOf(patientId))
          (
            id: stock.medicineId,
            name: stock.medicineName,
            strength: stock.strength,
          ),
      ],
    );
    final schedule = draft.copyWith(medicineId: medicineId);

    final saveError = await _schedules.save(schedule);
    if (!mounted) return;
    if (saveError != null) {
      setState(() {
        saving = false;
        error = saveError;
      });
      return;
    }

    await _syncStock(schedule);
    if (!mounted) return;
    Navigator.pop(
      context,
      isEdit
          ? 'Jadwal ${schedule.medicineName} diperbarui.'
          : 'Jadwal ${schedule.medicineName} disimpan. '
                'Pengingat akan berbunyi pukul ${schedule.timesLabel}.',
    );
  }

  /// Menyamakan data stok (D5) dengan jadwal yang baru disimpan.
  Future<void> _syncStock(MedicationSchedule schedule) async {
    try {
      await _stocks.updateMedicineInfo(
        patientId: schedule.patientId,
        medicineId: schedule.medicineId,
        medicineName: schedule.medicineName,
        strength: schedule.strength,
        unit: schedule.doseUnit,
      );

      final owned = int.tryParse(stockController.text.trim());
      if (isEdit || owned == null || owned <= 0) return;

      final existing = _stocks.stockOf(schedule.patientId, schedule.medicineId);
      if (existing == null) {
        await _stocks.addStock(
          patientId: schedule.patientId,
          medicineId: schedule.medicineId,
          medicineName: schedule.medicineName,
          strength: schedule.strength,
          unit: schedule.doseUnit,
          amount: owned,
        );
      } else {
        await _stocks.setQuantity(
          patientId: schedule.patientId,
          medicineId: schedule.medicineId,
          quantity: owned,
        );
      }
    } catch (e) {
      // Jadwal sudah tersimpan; kegagalan stok tidak boleh membatalkannya.
      debugPrint('Stok obat tidak bisa diperbarui: $e');
    }
  }

  Future<void> delete() async {
    final schedule = widget.schedule!;
    final ok = await confirmDialog(
      context,
      title: 'Hapus jadwal ${schedule.medicineName}?',
      message:
          'Pengingat obat ini akan dihentikan. Data stok obatnya tidak ikut '
          'terhapus.',
      confirmLabel: 'Hapus',
    );
    if (!ok) return;
    final deleted = await _schedules.delete(schedule.id);
    if (!mounted) return;
    if (!deleted) {
      setState(
        () => error =
            'Jadwal belum terhapus. Periksa koneksi internet lalu coba lagi.',
      );
      return;
    }
    if (mounted) {
      Navigator.pop(context, 'Jadwal ${schedule.medicineName} dihapus.');
    }
  }

  // ---------------- Tampilan ----------------

  /// Pilihan jumlah minum per hari dan daftar jam minum.
  Widget _timesEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final perDay in _frequencyPresets.keys)
              ChoiceChip(
                label: Text('${perDay}x sehari'),
                selected: times.length == perDay,
                onSelected: (_) => applyFrequency(perDay),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < times.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: PickerField(
                    icon: Icons.alarm_rounded,
                    text: 'Pukul ${times[i].label}',
                    onTap: () => editTime(i),
                  ),
                ),
                if (times.length > 1)
                  IconButton(
                    tooltip: 'Hapus jam ${times[i].label}',
                    onPressed: () => removeTime(i),
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      color: AppColors.red,
                    ),
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: addTime,
            icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('Tambah jam minum'),
          ),
        ),
      ],
    );
  }

  /// Tanggal selesai, pilihan cepat lama minum, dan keterangannya.
  Widget _endDateEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerField(
          icon: Icons.event_rounded,
          text: formatDate(endDate),
          onTap: pickEndDate,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(key: label, value: days) in _durations.entries)
              ChoiceChip(
                label: Text(label),
                selected: durationDays == days,
                onSelected: (_) => applyDuration(days),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 8),
          child: Text(
            durationDays >= 1
                ? 'Lama minum: $durationDays hari'
                : 'Tanggal selesai sebelum tanggal mulai',
            style: TextStyle(
              color: durationDays >= 1 ? AppColors.textSoft : AppColors.red,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final unitChoices = {..._units, unit}.toList();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(isEdit ? 'Ubah Jadwal Obat' : 'Tambah Jadwal Obat'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Hapus jadwal',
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
              if (!isEdit) ...[
                ScanLabelCard(
                  onScan: scanLabel,
                  scannedName: scan?.medicine.displayName,
                  notes: scan?.notes ?? const [],
                  caution: scan?.caution,
                  checkCount: needsCheck.length,
                ),
                const SizedBox(height: 24),
              ],
              const FieldLabel('Nama obat'),
              NeedsCheck(
                id: 'name',
                active: needsCheck.contains('name'),
                child: TextField(
                  key: const Key('medicine-name-field'),
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => _checked('name'),
                  decoration: const InputDecoration(
                    hintText: 'Contoh: Amlodipin',
                    prefixIcon: Icon(Icons.medication_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Kekuatan obat (opsional)'),
              NeedsCheck(
                id: 'strength',
                active: needsCheck.contains('strength'),
                child: TextField(
                  key: const Key('medicine-strength-field'),
                  controller: strengthController,
                  onChanged: (_) => _checked('strength'),
                  decoration: const InputDecoration(
                    hintText: 'Contoh: 5 mg',
                    prefixIcon: Icon(Icons.science_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const FieldLabel('Sekali minum'),
              NeedsCheck(
                id: 'dose',
                active: needsCheck.contains('dose'),
                hint: _doseHint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DoseStepper(
                      amount: doseAmount,
                      unit: unit,
                      onChanged: (value) => setState(() {
                        doseAmount = value;
                        needsCheck.remove('dose');
                      }),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final choice in unitChoices)
                          ChoiceChip(
                            label: Text(choice),
                            selected: unit == choice,
                            onSelected: (_) => setState(() {
                              unit = choice;
                              needsCheck.remove('dose');
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const FieldLabel('Jam minum'),
              NeedsCheck(
                id: 'times',
                active: needsCheck.contains('times'),
                hint: 'Jam minum tidak tertulis jelas di etiket. Atur sesuai '
                    'anjuran dokter atau apoteker.',
                child: _timesEditor(),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Aturan minum'),
              NeedsCheck(
                id: 'meal',
                active: needsCheck.contains('meal'),
                hint: 'Aturan makan tidak terbaca di etiket. Periksa lagi.',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in MealTiming.values)
                      ChoiceChip(
                        label: Text(option.label),
                        selected: meal == option,
                        onSelected: (_) => setState(() {
                          meal = option;
                          needsCheck.remove('meal');
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const FieldLabel('Tanggal mulai'),
              PickerField(
                icon: Icons.play_circle_outline_rounded,
                text: formatDate(startDate),
                onTap: pickStartDate,
              ),
              const SizedBox(height: 16),
              const FieldLabel('Tanggal selesai'),
              NeedsCheck(
                id: 'end',
                active: needsCheck.contains('end'),
                hint: _endDateHint,
                child: _endDateEditor(),
              ),
              const SizedBox(height: 20),
              const FieldLabel('Catatan (opsional)'),
              TextField(
                controller: noteController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Contoh: obat tensi, jangan diminum dobel',
                ),
              ),
              if (!isEdit) ...[
                const SizedBox(height: 20),
                const FieldLabel('Jumlah obat yang dimiliki (opsional)'),
                NeedsCheck(
                  id: 'stock',
                  active: needsCheck.contains('stock'),
                  child: TextField(
                    key: const Key('initial-stock-field'),
                    controller: stockController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => _checked('stock'),
                    decoration: InputDecoration(
                      hintText: 'Contoh: 30',
                      prefixIcon: const Icon(Icons.inventory_2_outlined),
                      suffixText: unit,
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 8),
                  child: Text(
                    'Dipakai untuk memperkirakan kapan obat habis.',
                    style: TextStyle(color: AppColors.textSoft, fontSize: 13),
                  ),
                ),
              ],
              if (error != null) ErrorBox(error!),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('save-schedule-button'),
                onPressed: saving ? null : save,
                child: saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Simpan jadwal'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol − dan + besar untuk jumlah obat sekali minum.
class _DoseStepper extends StatelessWidget {
  const _DoseStepper({
    required this.amount,
    required this.unit,
    required this.onChanged,
  });

  final int amount;
  final String unit;
  final ValueChanged<int> onChanged;

  static const _max = 20;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'Kurangi',
            onPressed: amount > 1 ? () => onChanged(amount - 1) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          Expanded(
            child: Text(
              '$amount $unit',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Tambah',
            onPressed: amount < _max ? () => onChanged(amount + 1) : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
