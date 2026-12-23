import '../utils.dart';
import 'dose_log.dart';
import 'health_record.dart';
import 'medication_schedule.dart';

/// Kapan sesuatu terjadi menurut ucapan pasien (AI-2 lapor bebas).
class SpokenTime {
  const SpokenTime({
    this.daysAgo = 0,
    this.time,
    this.partOfDay,
    this.estimated = false,
  });

  /// 0 = hari ini, 1 = kemarin, dan seterusnya.
  final int daysAgo;

  /// Jam yang disebut, atau perkiraan jika [estimated].
  final MedicationTime? time;

  /// `pagi`, `siang`, `sore`, atau `malam`, jika disebut.
  final String? partOfDay;

  /// True jika pasien hanya bilang "tadi pagi", jadi jamnya diperkirakan.
  final bool estimated;

  factory SpokenTime.fromAi(Map<String, dynamic> json) {
    final daysAgo = json['hari_lalu'];
    final time = _parseTime(json['jam']);
    final part = json['waktu'];
    return SpokenTime(
      daysAgo: daysAgo is int && daysAgo >= 0 && daysAgo <= 7 ? daysAgo : 0,
      time: time,
      partOfDay: part is String ? part : null,
      estimated: time != null && json['jam_perkiraan'] == true,
    );
  }

  /// Waktu pencatatan. Tanpa jam berarti sekarang; jam yang belum tiba juga
  /// menjadi sekarang karena pasien melaporkan hal yang sudah terjadi.
  DateTime resolve(DateTime now) {
    final day = DateTime(now.year, now.month, now.day - daysAgo);
    final at = time?.onDate(day);
    if (at == null) {
      return DateTime(day.year, day.month, day.day, now.hour, now.minute);
    }
    return at.isAfter(now) ? now : at;
  }

  /// True jika waktu dari [resolve] bukan jam yang benar-benar disebut.
  bool isGuess(DateTime now) =>
      estimated ||
      (time == null && daysAgo > 0) ||
      (time?.onDate(DateTime(now.year, now.month, now.day - daysAgo)).isAfter(now) ?? false);

  /// "08.00" atau "8:00". Null jika bukan jam yang benar.
  static MedicationTime? _parseTime(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{1,2})[.:](\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    return hour > 23 || minute > 59 ? null : MedicationTime(hour, minute);
  }
}

/// Satu obat yang disebut sudah diminum.
class SpokenMedicine {
  const SpokenMedicine({
    this.name,
    this.scheduledName,
    this.amount,
    this.unit,
    this.when = const SpokenTime(),
    this.needsCheck = false,
  });

  /// Nama yang diucapkan, atau null untuk "sudah minum obat" tanpa nama.
  final String? name;

  /// Nama obat di jadwal yang dikenali AI, sama persis dengan `displayName`.
  final String? scheduledName;

  final num? amount;
  final String? unit;
  final SpokenTime when;
  final bool needsCheck;

  /// Contoh: "2 tablet". Null jika pasien tidak menyebut jumlah.
  String? get amountText {
    final amount = this.amount;
    if (amount == null) return null;
    final number = amount == amount.roundToDouble() ? '${amount.round()}' : '$amount'.replaceAll('.', ',');
    return unit == null ? number : '$number $unit';
  }

  factory SpokenMedicine.fromAi(Map<String, dynamic> json) => SpokenMedicine(
    name: _text(json['nama']),
    scheduledName: _text(json['nama_jadwal']),
    amount: json['jumlah'] is num ? json['jumlah'] as num : null,
    unit: _text(json['satuan']),
    when: SpokenTime.fromAi(json),
    needsCheck: json['perlu_dicek'] == true,
  );
}

/// Satu angka tensi atau gula darah yang disebut pasien.
class SpokenMeasurement {
  const SpokenMeasurement({
    this.systolic,
    this.diastolic,
    this.sugar,
    this.note = '',
    this.when = const SpokenTime(),
    this.needsCheck = false,
  });

  final int? systolic;
  final int? diastolic;
  final int? sugar;
  final String note;
  final SpokenTime when;
  final bool needsCheck;

  bool get isValid => sugar != null
      ? sugarError(sugar) == null
      : bloodPressureError(systolic, diastolic) == null;
}

/// Isi satu laporan suara, hasil Edge Function `ai` (`lapor_bebas`).
class VoiceReport {
  const VoiceReport({
    required this.transcript,
    this.medicines = const [],
    this.measurements = const [],
    this.complaint,
    this.notRecorded = const [],
  });

  /// Kalimat yang terdengar (atau diketik) apa adanya.
  final String transcript;
  final List<SpokenMedicine> medicines;
  final List<SpokenMeasurement> measurements;
  final String? complaint;

  /// Hal yang disebut tetapi tidak bisa dicatat, misalnya "belum minum metformin".
  final List<String> notRecorded;

  factory VoiceReport.fromAi(Map<String, dynamic> json, String transcript) {
    final measurements = [
      for (final item in _maps(json['tensi']))
        SpokenMeasurement(
          systolic: _int(item['atas']),
          diastolic: _int(item['bawah']),
          when: SpokenTime.fromAi(item),
          needsCheck: item['perlu_dicek'] == true,
        ),
      for (final item in _maps(json['gula']))
        SpokenMeasurement(
          // Angka yang tidak terbaca tidak boleh dianggap sebagai tensi.
          sugar: _int(item['nilai']) ?? -1,
          note: _text(item['keterangan']) == null ? '' : 'Gula darah ${_text(item['keterangan'])}',
          when: SpokenTime.fromAi(item),
          needsCheck: item['perlu_dicek'] == true,
        ),
    ];
    return VoiceReport(
      transcript: transcript,
      medicines: [for (final item in _maps(json['obat'])) SpokenMedicine.fromAi(item)],
      measurements: measurements.where((m) => m.isValid).toList(),
      complaint: _text(json['keluhan']),
      notRecorded: [
        if (json['tidak_dicatat'] case final List<dynamic> items)
          for (final item in items) ?_text(item),
      ],
    );
  }
}

/// Satu baris di layar ringkasan, siap dicatat setelah pasien menekan Simpan.
sealed class ReportItem {
  const ReportItem({this.checkHint});

  /// Alasan baris ini perlu diperiksa lagi (bingkai kuning), atau null.
  final String? checkHint;
}

/// Dosis dari jadwal obat yang akan ditandai sudah diminum (D4).
class DoseItem extends ReportItem {
  const DoseItem(this.dose, {super.checkHint});

  final Dose dose;

  /// Dosis ini sudah pernah dicatat, jadi tidak dicatat dua kali.
  bool get alreadyTaken => dose.status == DoseStatus.sudah;
}

/// Catatan kesehatan yang akan ditambahkan (D7): tensi, gula darah, keluhan,
/// atau obat di luar jadwal.
class RecordItem extends ReportItem {
  const RecordItem(this.record, {super.checkHint, this.offScheduleMedicine});

  final HealthRecord record;

  /// Nama obat jika catatan ini adalah obat yang tidak ada di jadwal.
  final String? offScheduleMedicine;
}

/// Awal catatan untuk obat yang tidak ada di jadwal.
const offSchedulePrefix = 'Minum obat di luar jadwal: ';

/// Menyusun baris ringkasan dari [report].
///
/// Obat dicocokkan dengan dosis di jadwal lewat [dosesOn]. Obat yang tidak ada
/// di jadwal hari itu menjadi catatan kesehatan supaya keluarga, klinik, dan
/// laporan dokter tetap bisa melihatnya.
List<ReportItem> buildReportItems(
  VoiceReport report, {
  required String patientId,
  required DateTime now,
  required List<Dose> Function(DateTime day) dosesOn,
}) {
  final doses = <String, DoseItem>{};
  final records = <RecordItem>[];

  void addRecord(HealthRecord Function(String id) build, {String? checkHint, String? medicine}) {
    // Beberapa catatan dibuat di saat yang sama, jadi id-nya diberi nomor.
    final record = build('${newId()}-${records.length}');
    records.add(RecordItem(record, checkHint: checkHint, offScheduleMedicine: medicine));
  }

  for (final medicine in report.medicines) {
    final day = DateTime(now.year, now.month, now.day - medicine.when.daysAgo);
    final candidates = dosesOn(day);
    final matches = _matchDoses(medicine, candidates, now);
    if (matches.isNotEmpty) {
      for (final dose in matches) {
        doses[dose.doseKey] = DoseItem(dose, checkHint: _doseHint(medicine, dose, now));
      }
      continue;
    }
    final name = medicine.name ?? medicine.scheduledName;
    if (name == null) continue;
    final label = '${name[0].toUpperCase()}${name.substring(1)}';
    addRecord(
      (id) => HealthRecord(
        id: id,
        patientId: patientId,
        type: RecordType.keluhan,
        time: medicine.when.resolve(now),
        note: [offSchedulePrefix + label, ?medicine.amountText].join(' '),
      ),
      checkHint: medicine.needsCheck ? _unclearName : null,
      medicine: label,
    );
  }

  for (final item in report.measurements) {
    addRecord(
      (id) => HealthRecord(
        id: id,
        patientId: patientId,
        type: item.sugar != null ? RecordType.gulaDarah : RecordType.tensi,
        time: item.when.resolve(now),
        systolic: item.systolic,
        diastolic: item.diastolic,
        sugar: item.sugar,
        note: item.note,
      ),
      checkHint: item.needsCheck
          ? 'Angkanya kurang jelas terdengar. Cocokkan dengan alat ukur.'
          : item.when.isGuess(now)
          ? 'Jamnya perkiraan. Tekan pensil untuk mengubah.'
          : null,
    );
  }

  final complaint = report.complaint;
  if (complaint != null) {
    addRecord(
      (id) => HealthRecord(
        id: id,
        patientId: patientId,
        type: RecordType.keluhan,
        time: now,
        note: complaint.length > 200 ? complaint.substring(0, 200) : complaint,
      ),
    );
  }

  return [...doses.values, ...records];
}

const _unclearName = 'Nama obat kurang jelas terdengar. Pastikan sudah benar.';

/// Alasan dosis yang dicocokkan perlu diperiksa pasien, atau null.
String? _doseHint(SpokenMedicine medicine, Dose dose, DateTime now) {
  if (dose.status == DoseStatus.sudah) return null;
  final amount = medicine.amount;
  if (amount != null && amount != dose.schedule.doseAmount) {
    return 'Anda menyebut ${medicine.amountText}, jadwalnya ${dose.schedule.doseLabel}. '
        'Yang dicatat sesuai jadwal. Tanyakan ke dokter kalau jumlahnya memang berbeda.';
  }
  if (dose.scheduled.time.isAfter(now)) {
    return 'Jadwalnya baru pukul ${dose.time}. Pastikan obat ini memang sudah diminum.';
  }
  if (medicine.name == null && medicine.scheduledName == null) {
    return 'Nama obat tidak disebut. Pastikan ini obat yang Anda minum.';
  }
  return medicine.needsCheck ? _unclearName : null;
}

/// Dosis yang dimaksud pasien di antara [doses] pada hari itu.
List<Dose> _matchDoses(SpokenMedicine medicine, List<Dose> doses, DateTime now) {
  final name = medicine.name;
  final scheduledName = medicine.scheduledName;
  final hasName = name != null || scheduledName != null;
  final sameMedicine = !hasName
      ? doses
      : doses.where((d) {
          if (scheduledName != null) return d.schedule.displayName == scheduledName;
          return _sameName(name!, d.schedule.medicineName);
        }).toList();
  if (sameMedicine.isEmpty) return const [];

  final time = _slotFor(medicine.when, sameMedicine, now);
  final slot = sameMedicine.where((d) => d.scheduled.time == time);
  // "Sudah minum obat" tanpa nama berarti semua obat di jam itu.
  return hasName ? [slot.first] : slot.toList();
}

/// Jam dosis yang paling cocok dengan waktu yang disebut.
///
/// Tanpa waktu: dosis terakhir yang jamnya sudah tiba, supaya "sudah minum"
/// tidak mencatat dosis malam saat dosis pagi yang dimaksud. Jika belum ada
/// yang tiba, dosis paling awal.
DateTime _slotFor(SpokenTime when, List<Dose> doses, DateTime now) {
  final times = {for (final d in doses) d.scheduled.time}.toList()..sort();
  final spoken = when.time;
  if (spoken != null) {
    int distance(DateTime t) => (t.hour * 60 + t.minute - spoken.minutesOfDay).abs();
    return times.reduce((a, b) => distance(b) < distance(a) ? b : a);
  }
  return times.lastWhere((t) => !t.isAfter(now), orElse: () => times.first);
}

/// "amlodipine" sama dengan "Amlodipin", tetapi "obat" tidak sama dengan apa pun.
bool _sameName(String spoken, String scheduled) {
  String plain(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  final a = plain(spoken);
  final b = plain(scheduled);
  if (a.length < 4 || b.length < 4) return a == b;
  return a.startsWith(b) || b.startsWith(a);
}

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

int? _int(Object? value) => value is int ? value : null;

List<Map<String, dynamic>> _maps(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
];
