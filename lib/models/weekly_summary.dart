import '../utils.dart';
import 'dose_log.dart';

/// Satu minggu ringkasan (AI-3): Senin sampai Minggu.
class WeekPeriod {
  WeekPeriod(DateTime start)
    : start = dateOnly(start),
      end = DateTime(start.year, start.month, start.day + 6);

  final DateTime start;
  final DateTime end;

  /// Dokumen konsep: keluarga menerima ringkasan setiap Minggu malam.
  /// Mulai pukul ini, minggu yang sedang berjalan sudah boleh diringkas.
  static const readyHour = 20;

  /// Minggu terakhir yang sudah boleh diringkas pada [now]:
  /// minggu ini jika sudah Minggu malam, selain itu minggu lalu.
  factory WeekPeriod.latest(DateTime now) {
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final thisWeekDone = now.weekday == DateTime.sunday && now.hour >= readyHour;
    return WeekPeriod(thisWeekDone ? monday : DateTime(monday.year, monday.month, monday.day - 7));
  }

  List<DateTime> get days => [for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + i)];

  /// Contoh: "7–13 Des 2026", atau "30 Nov – 6 Des 2026".
  String get label {
    final endText = formatShortDate(end);
    if (start.month == end.month && start.year == end.year) return '${start.day}–$endText';
    final startText = formatShortDate(start);
    final startShort = start.year == end.year ? startText.substring(0, startText.lastIndexOf(' ')) : startText;
    return '$startShort – $endText';
  }

  /// Contoh: "2026-12-07".
  String get startKey => isoDate(start);

  @override
  bool operator ==(Object other) => other is WeekPeriod && other.start == start;

  @override
  int get hashCode => start.hashCode;
}

/// "2026-12-07"
String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// Catatan satu obat dalam seminggu.
class MedicineWeek {
  MedicineWeek(this.name);

  final String name;
  int taken = 0;
  int total = 0;

  /// Contoh: ["Sabtu malam", "Minggu pagi"].
  final missedAt = <String>[];
}

/// Angka seminggu yang dihitung aplikasi, lalu dikirim ke AI untuk
/// dituliskan menjadi kalimat. AI tidak menghitung apa pun.
///
/// Tidak berisi nama pasien: hanya nama obat, angka, dan isi keluhan.
class WeeklyDigest {
  WeeklyDigest({
    required this.period,
    required this.medicines,
    required this.stocks,
    required this.complaints,
    this.nextControl,
  });

  /// Menghitung dari dosis tiap hari (D2 + D4), stok (D5), keluhan (D7),
  /// dan jadwal kontrol (D6).
  ///
  /// Hanya dosis yang sudah selesai (diminum, dilewati, atau terlewat) yang
  /// dihitung; dosis yang masih menunggu jawaban tidak ikut.
  factory WeeklyDigest.build({
    required WeekPeriod period,
    required List<Dose> Function(DateTime day) dosesOn,
    List<({String name, int days})> stocks = const [],
    List<({DateTime time, String text})> complaints = const [],
    DateTime? nextControl,
  }) {
    final medicines = <String, MedicineWeek>{};
    for (final day in period.days) {
      for (final dose in dosesOn(day)) {
        if (!dose.status.isFinal) continue;
        final name = dose.schedule.displayName;
        final medicine = medicines.putIfAbsent(name, () => MedicineWeek(name));
        medicine.total++;
        if (dose.status == DoseStatus.sudah) {
          medicine.taken++;
        } else {
          final when = '${dayName(day)} ${partOfDay(dose.scheduled.time)}';
          if (!medicine.missedAt.contains(when)) medicine.missedAt.add(when);
        }
      }
    }
    final inPeriod = [
      for (final complaint in complaints)
        if (!dateOnly(complaint.time).isBefore(period.start) && !dateOnly(complaint.time).isAfter(period.end))
          complaint,
    ]..sort((a, b) => a.time.compareTo(b.time));

    return WeeklyDigest(
      period: period,
      medicines: medicines.values.toList(),
      stocks: [...stocks]..sort((a, b) => a.days.compareTo(b.days)),
      complaints: inPeriod,
      nextControl: nextControl == null || dateOnly(nextControl).isBefore(period.end) ? null : dateOnly(nextControl),
    );
  }

  final WeekPeriod period;
  final List<MedicineWeek> medicines;
  final List<({String name, int days})> stocks;
  final List<({DateTime time, String text})> complaints;
  final DateTime? nextControl;

  int get taken => medicines.fold(0, (sum, m) => sum + m.taken);
  int get total => medicines.fold(0, (sum, m) => sum + m.total);

  /// Tidak diminum: dilewati atau tidak dijawab.
  int get missed => total - taken;

  /// Belum ada dosis yang selesai, jadi tidak ada yang bisa diringkas.
  bool get isEmpty => total == 0;

  /// Masukan untuk fitur `ringkasan_mingguan` di Edge Function `ai`.
  /// Batas panjang mengikuti pemeriksaan di Edge Function.
  Map<String, dynamic> toAiInput(String greeting) => {
    'sapaan': greeting,
    'periode': {'mulai': isoDate(period.start), 'selesai': isoDate(period.end)},
    'dosis': {'diminum': taken, 'total': total, 'terlewat': missed},
    'obat': [
      for (final m in medicines.take(20))
        {
          'nama': _cut(m.name, 80),
          'diminum': m.taken,
          'total': m.total,
          'terlewat_pada': [for (final when in m.missedAt.take(31)) _cut(when, 40)],
        },
    ],
    'stok': [
      for (final s in stocks.take(20)) {'nama': _cut(s.name, 80), 'sisa_hari': s.days.clamp(0, 3650)},
    ],
    'keluhan': [
      for (final c in complaints.take(30))
        if (c.text.trim().isNotEmpty) {'tanggal': isoDate(c.time), 'isi': _cut(c.text.trim(), 200)},
    ],
    if (nextControl != null) 'kontrol_berikutnya': isoDate(nextControl!),
  };

  static String _cut(String text, int max) => text.length <= max ? text : text.substring(0, max);
}

/// Sapaan yang boleh dikirim ke AI, dari gelar di nama pasien.
/// Nama pasien sendiri tidak pernah dikirim.
String greetingFor(String patientName) {
  final first = patientName.trim().split(RegExp(r'\s+')).first.toLowerCase();
  return switch (first) {
    'ibu' || 'bu' || 'bunda' || 'mama' || 'mamah' => 'Ibu',
    'bapak' || 'pak' || 'papa' || 'ayah' => 'Bapak',
    'kakek' || 'eyang' || 'opa' || 'engkong' => 'Kakek',
    'nenek' || 'oma' || 'uti' || 'emak' => 'Nenek',
    _ => 'Pasien',
  };
}

const _dayNames = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

String dayName(DateTime date) => _dayNames[date.weekday - 1];

/// "pagi", "siang", "sore", atau "malam".
String partOfDay(DateTime time) => switch (time.hour) {
  < 11 => 'pagi',
  < 15 => 'siang',
  < 18 => 'sore',
  _ => 'malam',
};

/// Ringkasan mingguan yang sudah dibuat AI dan disimpan (tabel
/// `weekly_summaries` di Supabase, dan salinannya di HP).
class WeeklySummary {
  const WeeklySummary({
    required this.patientId,
    required this.period,
    required this.text,
    required this.suggestions,
    required this.taken,
    required this.total,
    required this.needsCheck,
    required this.createdAt,
  });

  /// Dari hasil Edge Function `ringkasan_mingguan`. Angka diambil dari
  /// [digest] (dihitung aplikasi), bukan dari tulisan AI.
  factory WeeklySummary.fromAi({
    required String patientId,
    required WeeklyDigest digest,
    required Map<String, dynamic> result,
    required DateTime now,
  }) => WeeklySummary(
    patientId: patientId,
    period: digest.period,
    text: (result['ringkasan'] as String? ?? '').trim(),
    suggestions: _texts(result['saran']),
    taken: digest.taken,
    total: digest.total,
    needsCheck: _texts(result['perlu_dicek']),
    createdAt: now,
  );

  final String patientId;
  final WeekPeriod period;

  /// 3–5 kalimat dari AI.
  final String text;

  /// Saran tindakan untuk keluarga.
  final List<String> suggestions;

  final int taken;
  final int total;

  /// Peringatan dari Edge Function, misalnya angka di kalimat AI yang tidak
  /// ada di data.
  final List<String> needsCheck;
  final DateTime createdAt;

  int get missed => total - taken;
  int get percent => total == 0 ? 0 : (taken * 100 / total).round();

  String get key => summaryKey(patientId, period);

  Map<String, dynamic> toRow() => {
    'patient_id': patientId,
    'week_start': isoDate(period.start),
    'week_end': isoDate(period.end),
    'summary': text,
    'suggestions': suggestions,
    'doses_taken': taken,
    'doses_total': total,
    'needs_check': needsCheck,
  };

  factory WeeklySummary.fromRow(Map<String, dynamic> row) => WeeklySummary(
    patientId: row['patient_id'] as String,
    period: WeekPeriod(DateTime.parse(row['week_start'] as String)),
    text: row['summary'] as String,
    suggestions: _texts(row['suggestions']),
    taken: (row['doses_taken'] as num).toInt(),
    total: (row['doses_total'] as num).toInt(),
    needsCheck: _texts(row['needs_check']),
    createdAt: row['created_at'] == null ? DateTime.now() : DateTime.parse(row['created_at'] as String).toLocal(),
  );

  Map<String, dynamic> toJson() => {...toRow(), 'created_at': createdAt.toUtc().toIso8601String()};

  factory WeeklySummary.fromJson(Map<String, dynamic> json) => WeeklySummary.fromRow(json);

  static List<String> _texts(Object? value) => [
    if (value is List)
      for (final item in value)
        if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}

String summaryKey(String patientId, WeekPeriod period) => '$patientId|${period.startKey}';
