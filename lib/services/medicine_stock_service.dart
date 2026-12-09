import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo_ids.dart';
import '../models/medication_schedule.dart';
import '../models/medicine_stock.dart';
import '../utils.dart';
import 'medication_schedule_service.dart';
import 'medication_schedule_source.dart';

/// Status hasil pengurangan stok setelah dosis dikonfirmasi diminum.
enum StockConsumptionStatus {
  /// Stok berhasil dikurangi.
  reduced,

  /// ID dosis ini sudah pernah diproses, jadi stok tidak dikurangi lagi.
  duplicate,

  /// Tidak ada data stok untuk obat tersebut.
  notFound,

  /// Parameter tidak valid (misalnya jumlah nol atau ID dosis kosong).
  invalid,
}

/// Hasil pemanggilan [MedicineStockService.consumeForTakenDose].
class StockConsumptionResult {
  const StockConsumptionResult({
    required this.status,
    required this.reducedBy,
    this.stock,
  });

  final StockConsumptionStatus status;

  /// Jumlah stok yang benar-benar berkurang (tidak pernah negatif).
  final int reducedBy;

  /// Stok setelah perubahan. Null jika data tidak ditemukan.
  final MedicineStock? stock;
}

/// Mengelola stok obat pasien (fitur D5).
///
/// Semua data disimpan di SharedPreferences dalam satu key agar perubahan
/// stok dan catatan "ID dosis yang sudah diproses" tersimpan bersama.
class MedicineStockService extends ChangeNotifier {
  MedicineStockService({
    MedicationScheduleSource? scheduleSource,
    DateTime Function()? clock,
  }) : _scheduleSource = scheduleSource ?? medicationSchedules,
       _clock = clock ?? DateTime.now;

  static const storageKey = 'medicine_stock_data_v1';

  final MedicationScheduleSource _scheduleSource;
  final DateTime Function() _clock;

  late SharedPreferences _prefs;
  List<MedicineStock> _stocks = [];
  Set<String> _processedDoseIds = {};
  bool _initialized = false;

  /// Stok milik satu pasien, diurutkan berdasarkan nama obat.
  List<MedicineStock> stocksOf(String patientId) =>
      _stocks.where((stock) => stock.patientId == patientId).toList()..sort(
        (a, b) => a.medicineName.toLowerCase().compareTo(
          b.medicineName.toLowerCase(),
        ),
      );

  MedicineStock? stockOf(String patientId, String medicineId) => _stocks
      .where(
        (stock) =>
            stock.patientId == patientId && stock.medicineId == medicineId,
      )
      .firstOrNull;

  /// Daftar obat unik dari jadwal D2. Dipakai untuk pilihan saat menambah stok.
  List<MedicationSchedule> medicineOptionsFor(String patientId) {
    final byMedicine = <String, MedicationSchedule>{};
    for (final schedule in _scheduleSource.schedulesFor(patientId)) {
      byMedicine.putIfAbsent(schedule.medicineId, () => schedule);
    }
    return byMedicine.values.toList()..sort(
      (a, b) =>
          a.medicineName.toLowerCase().compareTo(b.medicineName.toLowerCase()),
    );
  }

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null) {
      _stocks = _demoStocks();
      await _save();
    } else {
      _load(saved);
    }
    _initialized = true;
  }

  /// Meminta UI menghitung ulang setelah jadwal D2 berubah.
  ///
  /// D2 cukup memanggil method ini setelah menyimpan jadwal; stok tidak
  /// diubah, tetapi perkiraan habis dan statusnya ikut diperbarui.
  void refresh() => notifyListeners();

  /// Menambah stok. Jika obat sudah punya data stok, jumlahnya ditambahkan.
  ///
  /// [amount] adalah jumlah yang dibeli/ditebus, bukan jumlah total.
  Future<MedicineStock> addStock({
    required String patientId,
    required String medicineId,
    required String medicineName,
    required int amount,
    String strength = '',
    String unit = 'tablet',
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Jumlah stok harus positif');
    }

    final existing = stockOf(patientId, medicineId);
    final now = _clock();
    final stock = existing == null
        ? MedicineStock(
            id: 'stock-$patientId-$medicineId',
            patientId: patientId,
            medicineId: medicineId,
            medicineName: medicineName,
            strength: strength,
            quantity: amount,
            unit: unit,
            updatedAt: now,
          )
        : existing.copyWith(
            medicineName: medicineName,
            strength: strength,
            unit: unit,
            quantity: existing.quantity + amount,
            updatedAt: now,
          );

    _stocks.removeWhere(
      (item) => item.patientId == patientId && item.medicineId == medicineId,
    );
    _stocks.add(stock);
    await _saveAndNotify();
    return stock;
  }

  /// Menyamakan nama, kekuatan, dan satuan stok dengan jadwal obat (D2).
  ///
  /// Dipanggil setelah jadwal diubah. Jumlah stok tidak berubah. Mengembalikan
  /// false jika stok belum ada atau datanya sudah sama.
  Future<bool> updateMedicineInfo({
    required String patientId,
    required String medicineId,
    required String medicineName,
    required String strength,
    required String unit,
  }) async {
    final existing = stockOf(patientId, medicineId);
    if (existing == null) return false;
    if (existing.medicineName == medicineName &&
        existing.strength == strength &&
        existing.unit == unit) {
      return false;
    }

    _stocks.removeWhere(
      (item) => item.patientId == patientId && item.medicineId == medicineId,
    );
    _stocks.add(
      existing.copyWith(
        medicineName: medicineName,
        strength: strength,
        unit: unit,
      ),
    );
    await _saveAndNotify();
    return true;
  }

  /// Mengubah jumlah stok menjadi [quantity] (bukan menambah).
  ///
  /// Nilai negatif otomatis dijadikan 0. Mengembalikan null jika stok belum ada.
  Future<MedicineStock?> setQuantity({
    required String patientId,
    required String medicineId,
    required int quantity,
  }) async {
    final existing = stockOf(patientId, medicineId);
    if (existing == null) return null;

    final stock = existing.copyWith(
      quantity: max(0, quantity),
      updatedAt: _clock(),
    );
    _stocks.removeWhere(
      (item) => item.patientId == patientId && item.medicineId == medicineId,
    );
    _stocks.add(stock);
    await _saveAndNotify();
    return stock;
  }

  /// Mengurangi stok ketika D4 mengonfirmasi obat benar-benar diminum.
  ///
  /// [doseRecordId] wajib unik untuk satu catatan dosis. ID yang sama tidak
  /// akan mengurangi stok dua kali, meskipun method ini dipanggil ulang.
  /// Method ini juga memastikan stok tidak pernah negatif.
  Future<StockConsumptionResult> consumeForTakenDose({
    required String patientId,
    required String medicineId,
    required String doseRecordId,
    int amount = 1,
    DateTime? takenAt,
  }) async {
    if (amount <= 0 || doseRecordId.trim().isEmpty) {
      return const StockConsumptionResult(
        status: StockConsumptionStatus.invalid,
        reducedBy: 0,
      );
    }

    final processedKey = '$patientId::$doseRecordId';
    if (_processedDoseIds.contains(processedKey)) {
      return StockConsumptionResult(
        status: StockConsumptionStatus.duplicate,
        reducedBy: 0,
        stock: stockOf(patientId, medicineId),
      );
    }

    final existing = stockOf(patientId, medicineId);
    if (existing == null) {
      return const StockConsumptionResult(
        status: StockConsumptionStatus.notFound,
        reducedBy: 0,
      );
    }

    final reducedBy = min(amount, existing.quantity);
    final stock = existing.copyWith(
      quantity: existing.quantity - reducedBy,
      updatedAt: takenAt ?? _clock(),
    );
    _stocks.removeWhere(
      (item) => item.patientId == patientId && item.medicineId == medicineId,
    );
    _stocks.add(stock);
    _processedDoseIds.add(processedKey);
    await _saveAndNotify();

    return StockConsumptionResult(
      status: StockConsumptionStatus.reduced,
      reducedBy: reducedBy,
      stock: stock,
    );
  }

  /// Total dosis per hari menurut jadwal D2 yang aktif pada [date].
  ///
  /// Mengembalikan 0 jika tidak ada jadwal aktif. Angka ini tidak di-hardcode;
  /// selalu dihitung dari jadwal obat.
  int dailyDoseFor(String patientId, String medicineId, {DateTime? date}) {
    final day = date ?? _clock();
    var total = 0;
    for (final schedule in _scheduleSource.schedulesFor(patientId)) {
      if (schedule.medicineId != medicineId) continue;
      if (!schedule.isActiveOn(day)) continue;
      total += schedule.dailyDoseAmount;
    }
    return total;
  }

  /// Perkiraan sisa hari. Null jika konsumsi harian belum diketahui.
  int? daysRemainingFor(String patientId, String medicineId, {DateTime? date}) {
    final stock = stockOf(patientId, medicineId);
    if (stock == null) return null;
    if (stock.quantity <= 0) return 0;

    final dailyDose = dailyDoseFor(patientId, medicineId, date: date);
    if (dailyDose <= 0) return null;
    return stock.quantity ~/ dailyDose;
  }

  /// Perkiraan tanggal stok habis.
  ///
  /// Contoh: 30 tablet ÷ 2 tablet/hari = 15 hari.
  /// Null jika belum ada jadwal aktif sehingga konsumsi harian tidak diketahui.
  DateTime? estimatedRunOutDate(
    String patientId,
    String medicineId, {
    DateTime? date,
  }) {
    final stock = stockOf(patientId, medicineId);
    if (stock == null) return null;

    final today = dateOnly(date ?? _clock());
    if (stock.quantity <= 0) return today;

    final dailyDose = dailyDoseFor(patientId, medicineId, date: date);
    if (dailyDose <= 0) return null;

    final days = stock.quantity ~/ dailyDose;
    return today.add(Duration(days: days));
  }

  /// Status stok: aman, menipis (≤ 7 hari), habis, atau belum bisa dihitung.
  StockLevel levelFor(String patientId, String medicineId, {DateTime? date}) {
    final stock = stockOf(patientId, medicineId);
    if (stock == null) return StockLevel.tidakDiketahui;
    if (stock.quantity <= 0) return StockLevel.habis;

    final days = daysRemainingFor(patientId, medicineId, date: date);
    if (days == null) return StockLevel.tidakDiketahui;
    return days <= 7 ? StockLevel.menipis : StockLevel.aman;
  }

  /// Data stok lengkap dengan hasil perhitungan untuk ditampilkan di UI.
  List<MedicineStockSummary> summariesOf(String patientId, {DateTime? date}) {
    return [
      for (final stock in stocksOf(patientId)) _summaryFor(stock, date: date),
    ];
  }

  MedicineStockSummary summaryFor(
    String patientId,
    String medicineId, {
    DateTime? date,
  }) {
    final stock = stockOf(patientId, medicineId);
    if (stock == null) {
      throw StateError(
        'Stok obat $medicineId tidak ditemukan untuk $patientId',
      );
    }
    return _summaryFor(stock, date: date);
  }

  MedicineStockSummary _summaryFor(MedicineStock stock, {DateTime? date}) {
    final dailyDose = dailyDoseFor(
      stock.patientId,
      stock.medicineId,
      date: date,
    );
    final days = daysRemainingFor(
      stock.patientId,
      stock.medicineId,
      date: date,
    );
    final runOut = estimatedRunOutDate(
      stock.patientId,
      stock.medicineId,
      date: date,
    );

    final level = stock.quantity <= 0
        ? StockLevel.habis
        : dailyDose <= 0
        ? StockLevel.tidakDiketahui
        : (days ?? 0) <= 7
        ? StockLevel.menipis
        : StockLevel.aman;

    return MedicineStockSummary(
      stock: stock,
      level: level,
      daysRemaining: days,
      runOutDate: runOut,
      dailyDose: dailyDose,
    );
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final data = {
      'stocks': [for (final stock in _stocks) stock.toJson()],
      'processedDoseIds': _processedDoseIds.toList(),
    };
    await _prefs.setString(storageKey, jsonEncode(data));
  }

  void _load(String saved) {
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      _stocks = [
        for (final item in data['stocks'] as List<dynamic>)
          MedicineStock.fromJson(item as Map<String, dynamic>),
      ];
      _processedDoseIds = {
        for (final item in data['processedDoseIds'] as List<dynamic>)
          item as String,
      };
    } catch (error) {
      // Data rusak tidak boleh membuat aplikasi gagal dibuka.
      debugPrint('Data stok obat tidak terbaca: $error');
      _stocks = [];
      _processedDoseIds = {};
    }
  }

  // ---------------- Data demo (selama D2/D4 belum terhubung) ----------------

  List<MedicineStock> _demoStocks() {
    final now = _clock();
    return [
      MedicineStock(
        id: 'stock-siti-med-amlodipin',
        patientId: DemoIds.siti,
        medicineId: 'med-amlodipin',
        medicineName: 'Amlodipin',
        strength: '5 mg',
        quantity: 4,
        unit: 'tablet',
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      MedicineStock(
        id: 'stock-siti-med-metformin',
        patientId: DemoIds.siti,
        medicineId: 'med-metformin',
        medicineName: 'Metformin',
        strength: '500 mg',
        quantity: 26,
        unit: 'tablet',
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
      MedicineStock(
        id: 'stock-budi-med-glimepirid',
        patientId: DemoIds.budi,
        medicineId: 'med-glimepirid',
        medicineName: 'Glimepirid',
        strength: '2 mg',
        quantity: 12,
        unit: 'tablet',
        updatedAt: now.subtract(const Duration(hours: 8)),
      ),
    ];
  }
}

/// Satu objek yang dipakai bersama oleh dashboard dan halaman stok.
final medicineStocks = MedicineStockService();
