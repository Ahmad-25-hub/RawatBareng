/// Status stok yang ditampilkan ke pasien dan keluarga (fitur D5).
enum StockLevel {
  /// Stok masih cukup lebih dari 7 hari.
  aman,

  /// Stok diperkirakan habis dalam 7 hari atau kurang.
  menipis,

  /// Jumlah stok sudah nol.
  habis,

  /// Belum ada jadwal aktif sehingga perkiraan habis belum bisa dihitung.
  tidakDiketahui,
}

/// Satu data stok obat milik pasien.
///
/// `medicineId` adalah penghubung ke model jadwal obat (D2). Stok tidak
/// menyimpan aturan minum; aturan minum tetap berasal dari jadwal D2.
class MedicineStock {
  const MedicineStock({
    required this.id,
    required this.patientId,
    required this.medicineId,
    required this.medicineName,
    required this.strength,
    required this.quantity,
    required this.unit,
    required this.updatedAt,
  });

  /// ID baris stok, bukan ID obat.
  final String id;

  final String patientId;

  /// ID obat yang sama dengan `MedicationSchedule.medicineId`.
  final String medicineId;

  final String medicineName;

  /// Kekuatan atau dosis obat, contoh: "5 mg".
  final String strength;

  /// Jumlah stok saat ini. Tidak boleh negatif.
  final int quantity;

  /// Satuan stok, contoh: "tablet" atau "kapsul".
  final String unit;

  final DateTime updatedAt;

  MedicineStock copyWith({
    int? quantity,
    DateTime? updatedAt,
    String? medicineName,
    String? strength,
    String? unit,
  }) => MedicineStock(
    id: id,
    patientId: patientId,
    medicineId: medicineId,
    medicineName: medicineName ?? this.medicineName,
    strength: strength ?? this.strength,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'patientId': patientId,
    'medicineId': medicineId,
    'medicineName': medicineName,
    'strength': strength,
    'quantity': quantity,
    'unit': unit,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory MedicineStock.fromJson(Map<String, dynamic> json) => MedicineStock(
    id: json['id'] as String,
    patientId: json['patientId'] as String,
    medicineId: json['medicineId'] as String,
    medicineName: json['medicineName'] as String,
    strength: json['strength'] as String? ?? '',
    quantity: json['quantity'] as int? ?? 0,
    unit: json['unit'] as String? ?? 'tablet',
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

/// Data stok yang sudah dilengkapi hasil perhitungan untuk ditampilkan.
///
/// Perhitungan disimpan di service, bukan di widget, supaya UI tetap sederhana
/// dan rumusnya mudah diuji.
class MedicineStockSummary {
  const MedicineStockSummary({
    required this.stock,
    required this.level,
    required this.daysRemaining,
    required this.runOutDate,
    required this.dailyDose,
  });

  final MedicineStock stock;
  final StockLevel level;

  /// `null` jika belum ada jadwal aktif (konsumsi per hari tidak diketahui).
  final int? daysRemaining;

  /// `null` jika belum ada jadwal aktif.
  final DateTime? runOutDate;

  /// Total dosis per hari menurut jadwal D2. 0 berarti belum ada jadwal.
  final int dailyDose;

  bool get canEstimate => runOutDate != null;
}
