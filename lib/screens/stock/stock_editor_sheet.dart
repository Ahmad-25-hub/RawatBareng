import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_user.dart';
import '../../models/medication_schedule.dart';
import '../../models/medicine_stock.dart';
import '../../services/medicine_stock_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Pilihan obat yang bisa ditambahkan stoknya.
class _MedicineChoice {
  const _MedicineChoice({
    required this.medicineId,
    required this.name,
    required this.strength,
    required this.unit,
  });

  final String medicineId;
  final String name;
  final String strength;
  final String unit;
}

/// Membuka formulir tambah stok.
Future<void> openAddStockSheet(
  BuildContext context,
  AppUser patient, {
  MedicineStockService? stockService,
}) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => StockEditorSheet.add(
      patient: patient,
      stockService: stockService ?? medicineStocks,
    ),
  );
  if (context.mounted && message != null) showMessage(context, message);
}

/// Membuka formulir ubah jumlah stok.
Future<void> openEditStockSheet(
  BuildContext context,
  AppUser patient,
  MedicineStock stock, {
  MedicineStockService? stockService,
}) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => StockEditorSheet.edit(
      patient: patient,
      stock: stock,
      stockService: stockService ?? medicineStocks,
    ),
  );
  if (context.mounted && message != null) showMessage(context, message);
}

/// Formulir bawah untuk menambah stok atau mengubah jumlah stok.
///
/// Dipisahkan dari halaman supaya halaman stok tetap fokus menampilkan data.
class StockEditorSheet extends StatefulWidget {
  const StockEditorSheet.add({
    super.key,
    required this.patient,
    required this.stockService,
  }) : stock = null;

  const StockEditorSheet.edit({
    super.key,
    required this.patient,
    required this.stock,
    required this.stockService,
  });

  final AppUser patient;
  final MedicineStock? stock;
  final MedicineStockService stockService;

  bool get isEdit => stock != null;

  @override
  State<StockEditorSheet> createState() => _StockEditorSheetState();
}

class _StockEditorSheetState extends State<StockEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  List<_MedicineChoice> _choices = [];
  String? _selectedMedicineId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.isEdit ? '${widget.stock!.quantity}' : '1',
    );
    _choices = _buildChoices();
    _selectedMedicineId = _choices.firstOrNull?.medicineId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  List<_MedicineChoice> _buildChoices() {
    final byMedicine = <String, _MedicineChoice>{};

    for (final schedule in widget.stockService.medicineOptionsFor(
      widget.patient.id,
    )) {
      byMedicine[schedule.medicineId] = _choiceFromSchedule(schedule);
    }

    // Stok yang sudah ada tetapi jadwalnya belum tercatat tetap bisa diubah.
    for (final stock in widget.stockService.stocksOf(widget.patient.id)) {
      byMedicine.putIfAbsent(
        stock.medicineId,
        () => _MedicineChoice(
          medicineId: stock.medicineId,
          name: stock.medicineName,
          strength: stock.strength,
          unit: stock.unit,
        ),
      );
    }

    return byMedicine.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  _MedicineChoice _choiceFromSchedule(MedicationSchedule schedule) =>
      _MedicineChoice(
        medicineId: schedule.medicineId,
        name: schedule.medicineName,
        strength: schedule.strength,
        unit: schedule.doseUnit,
      );

  _MedicineChoice? get _selectedChoice => _choices
      .where((choice) => choice.medicineId == _selectedMedicineId)
      .firstOrNull;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = int.parse(_amountController.text.trim());

    setState(() => _saving = true);
    try {
      if (widget.isEdit) {
        final updated = await widget.stockService.setQuantity(
          patientId: widget.patient.id,
          medicineId: widget.stock!.medicineId,
          quantity: amount,
        );
        if (!mounted) return;
        Navigator.pop(
          context,
          updated == null
              ? 'Stok tidak ditemukan.'
              : 'Jumlah ${updated.medicineName} diperbarui menjadi '
                    '${updated.quantity} ${updated.unit}.',
        );
        return;
      }

      final choice = _selectedChoice;
      if (choice == null) {
        setState(() => _saving = false);
        return;
      }
      final stock = await widget.stockService.addStock(
        patientId: widget.patient.id,
        medicineId: choice.medicineId,
        medicineName: choice.name,
        strength: choice.strength,
        unit: choice.unit,
        amount: amount,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        'Stok ${stock.medicineName} ditambah $amount ${stock.unit}. '
        'Sisa sekarang ${stock.quantity} ${stock.unit}.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, 'Gagal menyimpan stok: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final stock = widget.stock;

    return Container(
      margin: const EdgeInsets.all(12),
      padding: EdgeInsets.fromLTRB(
        22,
        16,
        22,
        22 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 46,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  widget.isEdit ? 'Ubah jumlah stok' : 'Tambah stok obat',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.isEdit
                      ? 'Masukkan jumlah total yang sekarang dimiliki.'
                      : 'Catat obat yang baru dibeli atau ditebus.',
                  style: const TextStyle(color: AppColors.textSoft),
                ),
                const SizedBox(height: 20),
                if (widget.isEdit) ...[
                  _SelectedMedicineCard(
                    name: stock!.medicineName,
                    strength: stock.strength,
                    quantity: stock.quantity,
                    unit: stock.unit,
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel('Jumlah total sekarang'),
                ] else if (_choices.isEmpty) ...[
                  const InfoNote(
                    icon: Icons.info_outline_rounded,
                    text:
                        'Belum ada jadwal obat. Tambahkan jadwal obat terlebih '
                        'dahulu agar stok bisa dihubungkan dengan obat yang benar.',
                  ),
                ] else ...[
                  const FieldLabel('Obat'),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedMedicineId,
                    items: [
                      for (final choice in _choices)
                        DropdownMenuItem(
                          value: choice.medicineId,
                          child: Text(
                            '${choice.name} ${choice.strength}'.trim(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectedMedicineId = value),
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel('Jumlah yang ditambahkan'),
                ],
                if (stock != null || _choices.isNotEmpty) ...[
                  TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.add_circle_outline_rounded),
                      suffixText:
                          stock?.unit ?? _selectedChoice?.unit ?? 'tablet',
                      hintText: 'Contoh: 30',
                    ),
                    validator: (value) {
                      final amount = int.tryParse(value?.trim() ?? '');
                      if (amount == null || amount < 0) {
                        return 'Masukkan jumlah yang benar';
                      }
                      if (!widget.isEdit && amount == 0) {
                        return 'Jumlah yang ditambahkan minimal 1';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final amount in const [1, 10, 30])
                        ActionChip(
                          // Saat mengubah, chip mengisi jumlah total (bukan
                          // menambah), jadi labelnya tanpa tanda "+".
                          label: Text(widget.isEdit ? '$amount' : '+$amount'),
                          onPressed: () {
                            final current =
                                int.tryParse(_amountController.text) ?? 0;
                            _amountController.text = widget.isEdit
                                ? '$amount'
                                : '${current + amount}';
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(widget.isEdit ? 'Simpan jumlah' : 'Tambah stok'),
                  ),
                ] else ...[
                  const SizedBox(height: 18),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Tutup'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedMedicineCard extends StatelessWidget {
  const _SelectedMedicineCard({
    required this.name,
    required this.strength,
    required this.quantity,
    required this.unit,
  });

  final String name;
  final String strength;
  final int quantity;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const SoftIcon(
            Icons.medication_rounded,
            color: AppColors.primary,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$name $strength'.trim(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            'Sisa $quantity $unit',
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
