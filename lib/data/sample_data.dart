import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils.dart';

// DATA CONTOH untuk tampilan dashboard.
// Nanti diganti data asli setelah fitur jadwal obat (D2), catat minum (D4),
// stok obat (D5), jadwal kontrol (D6), dan catatan kesehatan (D7) dibuat.

class Medicine {
  const Medicine({
    required this.name,
    required this.strength,
    required this.rule,
    required this.stock,
    required this.perDay,
    required this.color,
  });

  final String name;
  final String strength;
  final String rule;
  final int stock;
  final int perDay;
  final Color color;

  int get daysLeft => stock ~/ perDay;
}

enum DoseStatus { sudah, belum, terlewat }

class Dose {
  Dose(this.time, this.medicine, this.status);

  final String time;
  final Medicine medicine;
  DoseStatus status;
}

enum DayResult { lengkap, sebagian, terlewat }

class SampleData {
  static const amlodipin = Medicine(
    name: 'Amlodipin',
    strength: '5 mg',
    rule: 'Sesudah makan',
    stock: 4,
    perDay: 1,
    color: AppColors.red,
  );

  static const metformin = Medicine(
    name: 'Metformin',
    strength: '500 mg',
    rule: 'Sesudah makan',
    stock: 26,
    perDay: 2,
    color: AppColors.blue,
  );

  static const medicines = [amlodipin, metformin];

  static List<Dose> todayDoses() => [
        Dose('07.00', amlodipin, DoseStatus.sudah),
        Dose('07.00', metformin, DoseStatus.sudah),
        Dose('19.00', metformin, DoseStatus.belum),
      ];

  // Catatan kesehatan terakhir
  static const lastBloodPressure = '140/90';
  static const lastBloodSugar = '120';
  static const adherence = '86%'; // 18 dari 21 dosis

  // Riwayat 7 hari, dari 6 hari lalu sampai hari ini
  static const weekResults = [
    DayResult.lengkap,
    DayResult.lengkap,
    DayResult.sebagian,
    DayResult.lengkap,
    DayResult.terlewat,
    DayResult.lengkap,
    DayResult.sebagian,
  ];
  static const weekSystolic = [138, 142, 135, 150, 146, 136, 140];
  static const averageBloodPressure = '141/89';

  static List<String> get lastSevenDays => [
        for (var i = 6; i >= 0; i--) shortDay(DateTime.now().subtract(Duration(days: i))),
      ];

  // Jadwal kontrol
  static const daysToControl = 9;
  static DateTime get nextControl => DateTime.now().add(const Duration(days: daysToControl));
  static const controlPlace = 'Poli Penyakit Dalam · RSUD Kota';

  // Contoh ringkasan mingguan (nanti dibuat oleh AI-3)
  static String weeklySummary(String name) =>
      'Minggu ini $name minum 18 dari 21 dosis (86%). Obat malam beberapa kali '
      'terlewat di akhir pekan. Tensi rata-rata 141/89, sedikit di atas biasanya. '
      'Stok Amlodipin habis 4 hari lagi.';

  static const suggestions = [
    'Majukan pengingat obat malam ke pukul 18.30.',
    'Segera urus rujukan untuk menebus Amlodipin.',
  ];
}
