import '../models/dose_log.dart';

// DATA CONTOH untuk ringkasan AI mingguan (nanti dibuat oleh fitur AI-3).
// Semua fitur dasar (D1–D8) sudah memakai data asli dari services/.

class SampleData {
  // Angka kepatuhan dihitung kode dari catatan minum (D4). Kalimat lainnya
  // masih contoh sampai AI-3 dibuat.
  static String weeklySummary(String name, Adherence adherence) =>
      'Minggu ini $name minum ${adherence.taken} dari ${adherence.total} dosis '
      '(${adherence.label}). Obat malam beberapa kali terlewat di akhir pekan. '
      'Tensi rata-rata 141/89, sedikit di atas biasanya.';

  static const suggestions = [
    'Majukan pengingat obat malam ke pukul 18.30.',
    'Segera urus rujukan untuk menebus Amlodipin.',
  ];
}
