import 'medication_schedule.dart';

/// Kolom hasil pindai etiket yang bisa ditandai kuning ("periksa lagi").
///
/// Namanya sama dengan kolom `kolom_perlu_dicek` dari Edge Function `ai`.
abstract final class ScanField {
  static const name = 'nama';
  static const strength = 'kekuatan';
  static const dose = 'dosis_per_minum';
  static const unit = 'satuan';
  static const frequency = 'frekuensi_per_hari';
  static const timeOfDay = 'waktu';
  static const meal = 'aturan_makan';
  static const quantity = 'jumlah';
  static const times = 'usulan_jam';
}

/// Satu obat yang terbaca dari foto etiket (fitur AI-1).
///
/// Semua nilai bisa null kalau tidak terbaca. Hasil ini tidak pernah langsung
/// menjadi jadwal: pengguna wajib memeriksanya di formulir lalu menekan Simpan.
class ScannedMedicine {
  const ScannedMedicine({
    required this.name,
    this.strength,
    this.dosePerTake,
    this.unit,
    this.frequencyPerDay,
    this.timesOfDay = const [],
    this.mealRule,
    this.quantity,
    this.confidence = 0,
    this.suggestedTimes = const [],
    this.fieldsToCheck = const {},
  });

  final String name;

  /// Contoh: "5 mg".
  final String? strength;

  /// Bisa pecahan, misalnya 0.5 untuk setengah tablet.
  final double? dosePerTake;

  /// Contoh: "tablet".
  final String? unit;
  final int? frequencyPerDay;

  /// "pagi", "siang", "sore", "malam" sesuai tulisan di etiket.
  final List<String> timesOfDay;

  /// "sebelum", "sesudah", "saat", atau "bebas".
  final String? mealRule;

  /// Jumlah tablet/kapsul yang diberikan apotek.
  final int? quantity;

  /// Keyakinan AI 0–1 bahwa obat ini terbaca benar.
  final double confidence;

  /// Usulan jam minum, dihitung Edge Function dari waktu atau frekuensi.
  final List<MedicationTime> suggestedTimes;

  /// Kolom yang perlu diperiksa pengguna (lihat [ScanField]).
  final Set<String> fieldsToCheck;

  /// Jumlah sekali minum dalam bilangan bulat, sesuai formulir jadwal.
  /// Null kalau tidak terbaca atau berupa pecahan (misalnya ½ tablet).
  int? get wholeDose {
    final dose = dosePerTake;
    if (dose == null || dose != dose.roundToDouble() || dose < 1) return null;
    return dose.toInt();
  }

  /// Pilihan aturan makan di formulir. Null kalau etiket tidak menyebutnya.
  MealTiming? get mealTiming => switch (mealRule) {
    'sebelum' => MealTiming.sebelumMakan,
    'sesudah' => MealTiming.sesudahMakan,
    'saat' => MealTiming.saatMakan,
    'bebas' => MealTiming.bebas,
    _ => null,
  };

  /// Lama minum dari jumlah obat, misalnya 30 tablet, 1 tablet 2x sehari = 15
  /// hari. Null kalau salah satu angkanya tidak terbaca.
  int? get coveredDays {
    final total = quantity;
    final dose = wholeDose;
    final perDay = suggestedTimes.isNotEmpty
        ? suggestedTimes.length
        : frequencyPerDay;
    if (total == null || dose == null || perDay == null || perDay < 1) {
      return null;
    }
    final days = total ~/ (dose * perDay);
    return days >= 1 ? days : null;
  }

  /// Contoh: "1 tablet · 2x sehari · sesudah makan".
  String get summary {
    final parts = [
      if (dosePerTake != null) '${_number(dosePerTake!)} ${unit ?? ''}'.trim(),
      if (frequencyPerDay != null) '${frequencyPerDay}x sehari',
      if (mealTiming != null) mealTiming!.label.toLowerCase(),
    ];
    return parts.isEmpty ? 'Aturan minum tidak terbaca' : parts.join(' · ');
  }

  String get displayName => strength == null ? formName : '$formName $strength';

  /// Nama untuk formulir: "AMLODIPIN BESILAT" menjadi "Amlodipin Besilat".
  /// Nama yang sudah memakai huruf kecil dibiarkan.
  String get formName {
    if (name != name.toUpperCase()) return name;
    return name
        .toLowerCase()
        .split(' ')
        .map(
          (word) =>
              word.isEmpty ? word : word[0].toUpperCase() + word.substring(1),
        )
        .join(' ');
  }

  /// Satuan yang cocok dengan pilihan di formulir jadwal, misalnya "tab"
  /// menjadi "tablet". Satuan lain dipakai apa adanya.
  String? get formUnit {
    final value = unit?.toLowerCase();
    if (value == null) return null;
    if (value.startsWith('kaplet')) return 'kaplet';
    if (value.startsWith('tab')) return 'tablet';
    if (value.startsWith('kap') || value.startsWith('caps')) return 'kapsul';
    if (value.contains('sendok') || ['sdt', 'sdm', 'cth'].contains(value)) {
      return 'sendok';
    }
    if (value == 'ml' || value.startsWith('mili')) return 'ml';
    if (value.startsWith('tetes')) return 'tetes';
    if (['sach', 'saset', 'bungkus'].any(value.startsWith)) return 'sachet';
    return value;
  }

  /// Contoh: "0,5" atau "1".
  String? get doseText => dosePerTake == null ? null : _number(dosePerTake!);

  factory ScannedMedicine.fromJson(Map<String, dynamic> json) {
    return ScannedMedicine(
      name: (json['nama'] as String? ?? '').trim(),
      strength: _text(json['kekuatan']),
      dosePerTake: (json['dosis_per_minum'] as num?)?.toDouble(),
      unit: _text(json['satuan']),
      frequencyPerDay: (json['frekuensi_per_hari'] as num?)?.toInt(),
      timesOfDay: [
        for (final item in json['waktu'] as List<dynamic>? ?? const [])
          if (item is String) item,
      ],
      mealRule: _text(json['aturan_makan']),
      quantity: (json['jumlah'] as num?)?.toInt(),
      confidence: (json['yakin'] as num?)?.toDouble() ?? 0,
      suggestedTimes: [
        for (final item in json['usulan_jam'] as List<dynamic>? ?? const [])
          ?_parseTime(item),
      ],
      fieldsToCheck: {
        for (final item
            in json['kolom_perlu_dicek'] as List<dynamic>? ?? const [])
          if (item is String) item,
      },
    );
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// "07.00" atau "07:00" menjadi [MedicationTime].
  static MedicationTime? _parseTime(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{1,2})[.:](\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return null;
    return MedicationTime(hour, minute);
  }

  static String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString().replaceAll('.', ',');
}

/// Hasil lengkap pindai satu foto etiket.
class LabelScanResult {
  const LabelScanResult({
    required this.medicines,
    this.notes = const [],
    this.caution,
  });

  final List<ScannedMedicine> medicines;

  /// Hal yang perlu diperiksa, misalnya "jumlah tablet kurang jelas".
  final List<String> notes;

  /// Pesan tetap saat ada lebih dari satu obat: tanyakan ke apoteker.
  final String? caution;

  factory LabelScanResult.fromJson(Map<String, dynamic> json) {
    return LabelScanResult(
      medicines: [
        for (final item in json['obat'] as List<dynamic>? ?? const [])
          if (item is Map<String, dynamic>) ScannedMedicine.fromJson(item),
      ].where((medicine) => medicine.name.isNotEmpty).toList(),
      notes: [
        for (final item in json['perlu_dicek'] as List<dynamic>? ?? const [])
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ],
      caution: ScannedMedicine._text(json['catatan']),
    );
  }
}
