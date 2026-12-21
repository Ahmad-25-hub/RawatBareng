import '../utils.dart';
import 'dose_log.dart';
import 'health_record.dart';
import 'medication_schedule.dart';

/// Rentang catatan yang dirangkum laporan untuk dokter (AI-4).
class ReportPeriod {
  ReportPeriod(DateTime start, DateTime end) : start = dateOnly(start), end = dateOnly(end);

  final DateTime start;
  final DateTime end;

  /// Catatan minum di HP hanya 35 hari terakhir (`DoseLogService.historyDays`),
  /// jadi laporan merangkum paling lama 30 hari.
  static const maxDays = 30;

  /// Sejak sehari setelah [lastControl] sampai hari [now], paling lama
  /// [maxDays] hari.
  factory ReportPeriod.since(DateTime? lastControl, DateTime now) {
    final end = dateOnly(now);
    final earliest = DateTime(end.year, end.month, end.day - (maxDays - 1));
    var start = lastControl == null
        ? earliest
        : DateTime(lastControl.year, lastControl.month, lastControl.day + 1);
    if (start.isBefore(earliest)) start = earliest;
    if (start.isAfter(end)) start = end;
    return ReportPeriod(start, end);
  }

  List<DateTime> get days => [
    for (var day = start; !day.isAfter(end); day = DateTime(day.year, day.month, day.day + 1)) day,
  ];

  /// Contoh: "15 Nov – 13 Des 2026".
  String get label => dateRangeLabel(start, end);

  @override
  bool operator ==(Object other) => other is ReportPeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Satu obat di laporan, contoh: "Amlodipin 5 mg" dan
/// "1 tablet, 1x sehari (07.00), sesudah makan".
class ReportMedicine {
  const ReportMedicine(this.name, this.rule);

  final String name;
  final String rule;

  factory ReportMedicine.of(MedicationSchedule schedule) => ReportMedicine(
    schedule.displayName,
    '${schedule.doseLabel}, ${schedule.frequencyLabel} (${schedule.uniqueTimes.map((t) => t.label).join(', ')}), '
    '${schedule.instructionLabel.toLowerCase()}',
  );

  Map<String, dynamic> toJson() => {'name': name, 'rule': rule};

  factory ReportMedicine.fromJson(Map<String, dynamic> json) =>
      ReportMedicine(json['name'] as String? ?? '', json['rule'] as String? ?? '');
}

/// Satu nilai bertanggal, contoh 3 Des: "150/95".
class ReadingPoint {
  const ReadingPoint(this.date, this.value);

  final DateTime date;
  final String value;

  Map<String, dynamic> toJson() => {'date': isoDate(date), 'value': value};

  factory ReadingPoint.fromJson(Map<String, dynamic> json) =>
      ReadingPoint(DateTime.parse(json['date'] as String), json['value'] as String);
}

/// Angka ringkas tensi atau gula darah, dihitung aplikasi (bukan AI).
/// Tertinggi dan terendah tensi dipilih dari angka atas, sama seperti
/// Edge Function.
class ReadingStats {
  const ReadingStats({
    required this.count,
    required this.average,
    required this.first,
    required this.last,
    required this.highest,
    required this.lowest,
  });

  final int count;
  final String average;
  final ReadingPoint first;
  final ReadingPoint last;
  final ReadingPoint highest;
  final ReadingPoint lowest;

  /// [records] tensi atau gula darah dalam periode; null kalau kosong.
  static ReadingStats? of(List<HealthRecord> records) {
    if (records.isEmpty) return null;
    final sorted = [...records]..sort((a, b) => a.time.compareTo(b.time));
    final isPressure = sorted.first.type == RecordType.tensi;
    int key(HealthRecord r) => isPressure ? r.systolic! : r.sugar!;
    ReadingPoint point(HealthRecord r) => ReadingPoint(dateOnly(r.time), r.valueText);
    var highest = sorted.first;
    var lowest = sorted.first;
    for (final record in sorted) {
      if (key(record) > key(highest)) highest = record;
      if (key(record) < key(lowest)) lowest = record;
    }
    int mean(int Function(HealthRecord r) value) =>
        (sorted.fold<int>(0, (sum, r) => sum + value(r)) / sorted.length).round();
    return ReadingStats(
      count: sorted.length,
      average: isPressure ? '${mean((r) => r.systolic!)}/${mean((r) => r.diastolic!)}' : '${mean((r) => r.sugar!)}',
      first: point(sorted.first),
      last: point(sorted.last),
      highest: point(highest),
      lowest: point(lowest),
    );
  }

  Map<String, dynamic> toJson() => {
    'count': count,
    'average': average,
    'first': first.toJson(),
    'last': last.toJson(),
    'highest': highest.toJson(),
    'lowest': lowest.toJson(),
  };

  static ReadingStats? fromJson(Object? json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    ReadingPoint point(String key) => ReadingPoint.fromJson(Map<String, dynamic>.from(map[key] as Map));
    return ReadingStats(
      count: map['count'] as int,
      average: map['average'] as String,
      first: point('first'),
      last: point('last'),
      highest: point('highest'),
      lowest: point('lowest'),
    );
  }
}

/// Keluhan yang dicatat pasien (D7), dengan tanggalnya.
class ReportComplaint {
  const ReportComplaint(this.date, this.text);

  final DateTime date;
  final String text;

  Map<String, dynamic> toJson() => {'date': isoDate(date), 'text': text};

  factory ReportComplaint.fromJson(Map<String, dynamic> json) =>
      ReportComplaint(DateTime.parse(json['date'] as String), json['text'] as String);
}

/// Pertanyaan untuk dokter dari pasien atau keluarga, untuk satu jadwal kontrol.
class DoctorQuestion {
  DoctorQuestion({
    required this.id,
    required this.controlId,
    required this.patientId,
    required this.text,
    required this.createdAt,
    this.createdBy,
  });

  static const maxLength = 300;

  final String id;
  final String controlId;
  final String patientId;
  final String text;
  final DateTime createdAt;

  /// Akun yang menulis. Null kalau akunnya sudah dihapus.
  final String? createdBy;

  bool get fromFamily => createdBy != null && createdBy != patientId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'controlId': controlId,
    'patientId': patientId,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'createdBy': createdBy,
  };

  factory DoctorQuestion.fromJson(Map<String, dynamic> json) => DoctorQuestion(
    id: json['id'] as String,
    controlId: json['controlId'] as String,
    patientId: json['patientId'] as String,
    text: json['text'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    createdBy: json['createdBy'] as String?,
  );

  /// Kolom tabel `doctor_questions`. `created_by` diisi server.
  Map<String, dynamic> toRow() => {
    'id': id,
    'control_id': controlId,
    'patient_id': patientId,
    'question': text,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  factory DoctorQuestion.fromRow(Map<String, dynamic> row) => DoctorQuestion(
    id: row['id'] as String,
    controlId: row['control_id'] as String,
    patientId: row['patient_id'] as String,
    text: row['question'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    createdBy: row['created_by'] as String?,
  );
}

/// Data sejak kontrol terakhir yang dihitung aplikasi untuk laporan AI-4.
/// AI hanya menuliskannya; angka di laporan selalu diambil dari sini.
class DoctorReportData {
  DoctorReportData({
    required this.period,
    required this.taken,
    required this.total,
    required this.medicines,
    required this.bloodPressure,
    required this.sugar,
    required this.complaints,
    required this.questions,
  });

  final ReportPeriod period;
  final int taken;
  final int total;
  final List<ReportMedicine> medicines;

  /// Tensi dan gula darah dalam periode, urut waktu.
  final List<HealthRecord> bloodPressure;
  final List<HealthRecord> sugar;

  final List<ReportComplaint> complaints;
  final List<DoctorQuestion> questions;

  /// Batas Edge Function `laporan_dokter`.
  static const maxMedicines = 20;
  static const maxReadings = 120;
  static const maxComplaints = 60;
  static const maxQuestions = 10;

  /// Menghitung dosis selesai di [period] lewat [dosesOn], obat yang
  /// jadwalnya berjalan di periode itu, serta tensi, gula darah, dan keluhan
  /// dari [records].
  factory DoctorReportData.build({
    required ReportPeriod period,
    required List<MedicationSchedule> schedules,
    required List<Dose> Function(DateTime day) dosesOn,
    List<HealthRecord> records = const [],
    List<DoctorQuestion> questions = const [],
  }) {
    var taken = 0;
    var total = 0;
    for (final day in period.days) {
      for (final dose in dosesOn(day)) {
        if (!dose.status.isFinal) continue;
        total++;
        if (dose.status == DoseStatus.sudah) taken++;
      }
    }

    final medicines = <String, ReportMedicine>{};
    for (final schedule in schedules) {
      final overlaps = !dateOnly(schedule.startDate).isAfter(period.end) && !dateOnly(schedule.endDate).isBefore(period.start);
      if (overlaps) medicines.putIfAbsent(schedule.displayName, () => ReportMedicine.of(schedule));
    }

    bool inPeriod(HealthRecord r) => !dateOnly(r.time).isBefore(period.start) && !dateOnly(r.time).isAfter(period.end);
    List<HealthRecord> ofType(RecordType type) =>
        records.where((r) => r.type == type && inPeriod(r)).toList()..sort((a, b) => a.time.compareTo(b.time));

    // Angka di luar batas Edge Function (salah ketik) tidak ikut dilaporkan.
    final pressure = ofType(RecordType.tensi)
        .where((r) => r.systolic != null && r.diastolic != null)
        .where((r) => r.systolic! >= 50 && r.systolic! <= 300 && r.diastolic! >= 30 && r.diastolic! <= 200)
        .toList();
    final sugar = ofType(RecordType.gulaDarah).where((r) => r.sugar != null && r.sugar! >= 20 && r.sugar! <= 800).toList();

    return DoctorReportData(
      period: period,
      taken: taken,
      total: total,
      medicines: medicines.values.toList(),
      bloodPressure: _latest(pressure, maxReadings),
      sugar: _latest(sugar, maxReadings),
      complaints: [
        for (final record in _latest(ofType(RecordType.keluhan), maxComplaints))
          if (record.note.trim().isNotEmpty) ReportComplaint(dateOnly(record.time), _cut(record.note.trim(), 200)),
      ],
      questions: [...questions]..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
    );
  }

  int get percent => total == 0 ? 0 : (taken * 100 / total).round();

  ReadingStats? get bloodPressureStats => ReadingStats.of(bloodPressure);
  ReadingStats? get sugarStats => ReadingStats.of(sugar);

  /// Tidak ada yang bisa dilaporkan: tidak ada dosis selesai, catatan, atau pertanyaan.
  bool get isEmpty => total == 0 && bloodPressure.isEmpty && sugar.isEmpty && complaints.isEmpty && questions.isEmpty;

  /// Masukan Edge Function `laporan_dokter`. Tanpa nama pasien.
  Map<String, dynamic> toAiInput() => {
    'periode': {'mulai': isoDate(period.start), 'selesai': isoDate(period.end)},
    'kepatuhan': {'diminum': taken, 'total': total},
    'obat': [
      for (final medicine in medicines.take(maxMedicines))
        {'nama': _cut(medicine.name, 80), 'aturan': _cut(medicine.rule, 120)},
    ],
    'tensi': [
      for (final r in bloodPressure) {'tanggal': isoDate(r.time), 'sistolik': r.systolic, 'diastolik': r.diastolic},
    ],
    'gula_darah': [
      for (final r in sugar) {'tanggal': isoDate(r.time), 'nilai': r.sugar},
    ],
    'keluhan': [
      for (final c in complaints) {'tanggal': isoDate(c.date), 'isi': c.text},
    ],
    'pertanyaan': [
      for (final q in questions.take(maxQuestions)) _cut(q.text.trim(), DoctorQuestion.maxLength),
    ],
  };
}

/// Laporan satu halaman untuk dokter (AI-4). Angka dan daftar obat diambil
/// dari [DoctorReportData]; kalimat dari AI.
class DoctorReport {
  DoctorReport({
    required this.controlId,
    required this.patientId,
    required this.period,
    required this.taken,
    required this.total,
    required this.medicines,
    required this.bloodPressure,
    required this.sugar,
    required this.adherenceText,
    required this.trendText,
    required this.complaints,
    required this.questions,
    required this.questionIds,
    required this.createdAt,
    this.needsCheck = const [],
    this.fromAi = true,
  });

  final String controlId;
  final String patientId;
  final ReportPeriod period;
  final int taken;
  final int total;
  final List<ReportMedicine> medicines;
  final ReadingStats? bloodPressure;
  final ReadingStats? sugar;
  final String adherenceText;
  final String trendText;
  final List<String> complaints;

  /// Pertanyaan pasien dan keluarga yang sudah dirapikan, ditambah usulan AI.
  final List<String> questions;

  /// Pertanyaan yang sudah ikut dirangkum. Pertanyaan lain ditampilkan
  /// sebagai "Pertanyaan tambahan".
  final Set<String> questionIds;

  /// Peringatan angka dari Edge Function: angka di kalimat yang tidak ada di data.
  final List<String> needsCheck;
  final DateTime createdAt;

  /// False untuk laporan tanpa AI (saat AI gagal). Tidak disimpan di server.
  final bool fromAi;

  int get percent => total == 0 ? 0 : (taken * 100 / total).round();

  /// Dari jawaban Edge Function. Angka dan daftar obat dari [data], bukan AI.
  factory DoctorReport.fromAi({
    required String controlId,
    required String patientId,
    required DoctorReportData data,
    required Map<String, dynamic> result,
    required DateTime now,
  }) {
    final adherence = (result['kepatuhan'] as String? ?? '').trim();
    final trend = (result['tren'] as String? ?? '').trim();
    return DoctorReport(
      controlId: controlId,
      patientId: patientId,
      period: data.period,
      taken: data.taken,
      total: data.total,
      medicines: data.medicines,
      bloodPressure: data.bloodPressureStats,
      sugar: data.sugarStats,
      adherenceText: adherence.isEmpty ? _adherenceSentence(data) : adherence,
      trendText: trend.isEmpty ? _trendSentence(data) : trend,
      complaints: _strings(result['keluhan']),
      questions: _strings(result['pertanyaan_untuk_dokter']),
      questionIds: {for (final q in data.questions.take(DoctorReportData.maxQuestions)) q.id},
      needsCheck: _strings(result['perlu_dicek']),
      createdAt: now,
    );
  }

  /// Laporan tanpa AI dari data saja, supaya pasien tetap punya laporan saat
  /// AI gagal atau kuota habis.
  factory DoctorReport.withoutAi({
    required String controlId,
    required String patientId,
    required DoctorReportData data,
    required DateTime now,
  }) => DoctorReport(
    controlId: controlId,
    patientId: patientId,
    period: data.period,
    taken: data.taken,
    total: data.total,
    medicines: data.medicines,
    bloodPressure: data.bloodPressureStats,
    sugar: data.sugarStats,
    adherenceText: _adherenceSentence(data),
    trendText: _trendSentence(data),
    complaints: [for (final c in data.complaints) '${formatShortDate(c.date)}: ${c.text}'],
    questions: [for (final q in data.questions) q.text],
    questionIds: {for (final q in data.questions) q.id},
    createdAt: now,
    fromAi: false,
  );

  /// Pertanyaan yang ditambahkan setelah laporan dibuat.
  List<DoctorQuestion> extraQuestions(List<DoctorQuestion> all) =>
      [for (final q in all) if (!questionIds.contains(q.id)) q];

  Map<String, dynamic> get _content => {
    'medicines': [for (final m in medicines) m.toJson()],
    'blood_pressure': bloodPressure?.toJson(),
    'sugar': sugar?.toJson(),
    'adherence_text': adherenceText,
    'trend_text': trendText,
    'complaints': complaints,
    'questions': questions,
    'question_ids': questionIds.toList(),
    'needs_check': needsCheck,
  };

  /// Kolom tabel `doctor_reports`. `created_by` diisi server.
  Map<String, dynamic> toRow() => {
    'control_id': controlId,
    'patient_id': patientId,
    'period_start': isoDate(period.start),
    'period_end': isoDate(period.end),
    'doses_taken': taken,
    'doses_total': total,
    'content': _content,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  factory DoctorReport.fromRow(Map<String, dynamic> row) => _fromContent(
    controlId: row['control_id'] as String,
    patientId: row['patient_id'] as String,
    period: ReportPeriod(DateTime.parse(row['period_start'] as String), DateTime.parse(row['period_end'] as String)),
    taken: row['doses_taken'] as int,
    total: row['doses_total'] as int,
    content: Map<String, dynamic>.from(row['content'] as Map),
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
  );

  Map<String, dynamic> toJson() => {
    'controlId': controlId,
    'patientId': patientId,
    'start': isoDate(period.start),
    'end': isoDate(period.end),
    'taken': taken,
    'total': total,
    'content': _content,
    'createdAt': createdAt.toIso8601String(),
  };

  factory DoctorReport.fromJson(Map<String, dynamic> json) => _fromContent(
    controlId: json['controlId'] as String,
    patientId: json['patientId'] as String,
    period: ReportPeriod(DateTime.parse(json['start'] as String), DateTime.parse(json['end'] as String)),
    taken: json['taken'] as int,
    total: json['total'] as int,
    content: Map<String, dynamic>.from(json['content'] as Map),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  static DoctorReport _fromContent({
    required String controlId,
    required String patientId,
    required ReportPeriod period,
    required int taken,
    required int total,
    required Map<String, dynamic> content,
    required DateTime createdAt,
  }) => DoctorReport(
    controlId: controlId,
    patientId: patientId,
    period: period,
    taken: taken,
    total: total,
    medicines: [
      for (final item in content['medicines'] as List? ?? const []) ReportMedicine.fromJson(Map<String, dynamic>.from(item as Map)),
    ],
    bloodPressure: ReadingStats.fromJson(content['blood_pressure']),
    sugar: ReadingStats.fromJson(content['sugar']),
    adherenceText: content['adherence_text'] as String? ?? '',
    trendText: content['trend_text'] as String? ?? '',
    complaints: _strings(content['complaints']),
    questions: _strings(content['questions']),
    questionIds: _strings(content['question_ids']).toSet(),
    needsCheck: _strings(content['needs_check']),
    createdAt: createdAt,
  );
}

/// Contoh: "Diminum 80 dari 87 dosis (92%)."
String _adherenceSentence(DoctorReportData data) => data.total == 0
    ? 'Belum ada dosis yang tercatat di periode ini.'
    : 'Diminum ${data.taken} dari ${data.total} dosis (${data.percent}%).';

String _trendSentence(DoctorReportData data) {
  String describe(String name, String unit, ReadingStats? stats) => stats == null
      ? 'Belum ada catatan $name.'
      : '${name[0].toUpperCase()}${name.substring(1)}: ${stats.count} catatan, rata-rata ${stats.average} $unit, '
            'dari ${stats.first.value} (${formatShortDate(stats.first.date)}) '
            'menjadi ${stats.last.value} (${formatShortDate(stats.last.date)}).';
  return '${describe('tensi', 'mmHg', data.bloodPressureStats)} ${describe('gula darah', 'mg/dL', data.sugarStats)}';
}

List<String> _strings(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is String && item.trim().isNotEmpty) item.trim(),
];

List<T> _latest<T>(List<T> sorted, int max) => sorted.length <= max ? sorted : sorted.sublist(sorted.length - max);

String _cut(String text, int max) => text.length <= max ? text : text.substring(0, max);
