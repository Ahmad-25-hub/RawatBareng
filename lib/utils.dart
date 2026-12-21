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

/// Contoh: "5 Des 2026"
String formatShortDate(DateTime date) =>
    '${date.day} ${_months[date.month - 1].substring(0, 3)} ${date.year}';

/// Contoh: "7–13 Des 2026", "30 Nov – 6 Des 2026", atau
/// "29 Des 2025 – 4 Jan 2026".
String dateRangeLabel(DateTime start, DateTime end) {
  final endText = formatShortDate(end);
  if (dateOnly(start) == dateOnly(end)) return endText;
  if (start.month == end.month && start.year == end.year) return '${start.day}–$endText';
  final startText = formatShortDate(start);
  final startShort = start.year == end.year ? startText.substring(0, startText.lastIndexOf(' ')) : startText;
  return '$startShort – $endText';
}

/// Contoh: "2026-12-07".
String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// Contoh: "Sen"
String shortDay(DateTime date) => _shortDays[date.weekday - 1];

/// Contoh: "DES"
String shortMonth(DateTime date) => _months[date.month - 1].substring(0, 3).toUpperCase();

/// Contoh: "07.05"
String formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';

/// Tanggal tanpa jam, berguna untuk menghitung selisih hari.
DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

/// "Hari ini", "Kemarin", atau tanggal lengkap.
String dayLabel(DateTime date) {
  final diff = dateOnly(DateTime.now()).difference(dateOnly(date)).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Kemarin';
  return formatDate(date);
}

/// ID unik sederhana untuk data baru.
String newId() => 'id${DateTime.now().microsecondsSinceEpoch}';

String greeting() {
  final hour = DateTime.now().hour;
  if (hour < 11) return 'Selamat pagi';
  if (hour < 15) return 'Selamat siang';
  if (hour < 18) return 'Selamat sore';
  return 'Selamat malam';
}
