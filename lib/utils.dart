// Fungsi kecil untuk format tanggal dan sapaan dalam bahasa Indonesia.

const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _shortDays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const _months = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

/// Contoh: "Senin, 5 Desember 2026"
String formatDate(DateTime date) =>
    '${_days[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]} ${date.year}';

/// Contoh: "Sen"
String shortDay(DateTime date) => _shortDays[date.weekday - 1];

/// Contoh: "DES"
String shortMonth(DateTime date) => _months[date.month - 1].substring(0, 3).toUpperCase();

String greeting() {
  final hour = DateTime.now().hour;
  if (hour < 11) return 'Selamat pagi';
  if (hour < 15) return 'Selamat siang';
  if (hour < 18) return 'Selamat sore';
  return 'Selamat malam';
}
