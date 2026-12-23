import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/control_visit.dart';
import 'package:rawat_bareng/models/doctor_report.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/models/health_record.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/screens/control/doctor_report_card.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/doctor_report_pdf.dart';
import 'package:rawat_bareng/services/doctor_report_remote.dart';
import 'package:rawat_bareng/services/doctor_report_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu untuk tabel `doctor_reports` dan `doctor_questions`.
class FakeReportRemote implements DoctorReportRemote {
  final reports = <String, DoctorReport>{};
  final questions = <DoctorQuestion>[];
  bool offline = false;
  int inserts = 0;
  int replaces = 0;

  /// Laporan yang disimpan HP lain tepat sebelum HP ini menyimpan.
  DoctorReport? savedByOtherDevice;

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  @override
  Future<DoctorReport?> fetchReport(String controlId) async {
    _check();
    return reports[controlId];
  }

  @override
  Future<DoctorReport> insertReport(DoctorReport report) async {
    _check();
    inserts++;
    final other = savedByOtherDevice;
    if (other != null) reports[other.controlId] = other;
    return reports.putIfAbsent(report.controlId, () => report);
  }

  @override
  Future<DoctorReport> replaceReport(DoctorReport report) async {
    _check();
    replaces++;
    return reports[report.controlId] = report;
  }

  @override
  Future<List<DoctorQuestion>> fetchQuestions(String controlId) async {
    _check();
    return [for (final q in questions) if (q.controlId == controlId) q];
  }

  @override
  Future<DoctorQuestion> addQuestion(DoctorQuestion question) async {
    _check();
    questions.add(question);
    return question;
  }

  @override
  Future<void> deleteQuestion(DoctorQuestion question) async {
    _check();
    questions.removeWhere((q) => q.id == question.id);
  }
}

const patientId = 'pasien-siti';
const familyId = 'keluarga-rina';
final patient = AppUser(id: patientId, name: 'Ibu Siti Aminah', email: 'siti@contoh.id', role: Role.pasien);

/// Senin 21 Desember 2026 pukul 09.00.
final now = DateTime(2026, 12, 21, 9);

/// Kontrol H-2: laporan sudah waktunya disiapkan.
final visit = ControlVisit(id: 'kontrol-1', patientId: patientId, date: DateTime(2026, 12, 23, 9), place: 'RSUD Kota', doctor: 'dr. Hendra');

/// Kontrol H-9: laporan belum disiapkan otomatis.
final laterVisit = ControlVisit(id: 'kontrol-2', patientId: patientId, date: DateTime(2026, 12, 30, 9), place: 'RSUD Kota');

MedicationSchedule schedule(String id, String name, List<MedicationTime> times, {DateTime? end}) => MedicationSchedule(
  id: id,
  patientId: patientId,
  medicineId: 'med-$id',
  medicineName: name,
  strength: name == 'Amlodipin' ? '5 mg' : '500 mg',
  times: times,
  startDate: DateTime(2026, 11, 1),
  endDate: end ?? DateTime(2027, 1, 31),
  instruction: 'Sesudah makan',
);

final amlodipin = schedule('amlo', 'Amlodipin', const [MedicationTime(7, 0)]);
final metformin = schedule('metf', 'Metformin', const [MedicationTime(7, 0), MedicationTime(19, 0)]);
final oldVitamin = schedule('vit', 'Vitamin B', const [MedicationTime(7, 0)], end: DateTime(2026, 11, 30));

/// Metformin malam terlewat setiap Sabtu; malam ini belum waktunya.
List<Dose> dosesOn(DateTime day) => [
  for (final s in [amlodipin, metformin])
    for (final t in s.times)
      Dose(
        ScheduledDose(schedule: s, time: DateTime(day.year, day.month, day.day, t.hour, t.minute)),
        status: switch ((s.id, day.weekday, t.hour)) {
          _ when day == DateTime(2026, 12, 21) && t.hour == 19 => DoseStatus.belum,
          ('metf', DateTime.saturday, 19) => DoseStatus.terlewat,
          _ => DoseStatus.sudah,
        },
      ),
];

HealthRecord pressure(DateTime time, int sys, int dia) =>
    HealthRecord(id: 't$time', patientId: patientId, type: RecordType.tensi, time: time, systolic: sys, diastolic: dia);
HealthRecord sugar(DateTime time, int value) =>
    HealthRecord(id: 'g$time', patientId: patientId, type: RecordType.gulaDarah, time: time, sugar: value);
HealthRecord complaint(DateTime time, String text) =>
    HealthRecord(id: 'k$time', patientId: patientId, type: RecordType.keluhan, time: time, note: text);

final records = [
  pressure(DateTime(2026, 12, 6, 8), 160, 100), // sebelum periode
  pressure(DateTime(2026, 12, 8, 8), 150, 95),
  pressure(DateTime(2026, 12, 14, 8), 142, 90),
  pressure(DateTime(2026, 12, 15, 8), 1400, 90), // salah ketik
  pressure(DateTime(2026, 12, 20, 8), 135, 85),
  sugar(DateTime(2026, 12, 10, 7), 130),
  sugar(DateTime(2026, 12, 17, 7), 118),
  complaint(DateTime(2026, 12, 1, 9), 'keluhan lama'),
  complaint(DateTime(2026, 12, 10, 9), 'pusing pagi hari'),
  complaint(DateTime(2026, 12, 16, 9), 'x' * 250),
];

DoctorQuestion question(String id, String text, {String by = patientId, int day = 18, String controlId = 'kontrol-1'}) =>
    DoctorQuestion(
      id: id,
      controlId: controlId,
      patientId: patientId,
      text: text,
      createdAt: DateTime(2026, 12, day, 10),
      createdBy: by,
    );

/// Kontrol terakhir 7 Desember: periode 8–21 Desember.
DoctorReportData sampleData(List<DoctorQuestion> questions, {bool empty = false}) => DoctorReportData.build(
  period: ReportPeriod.since(DateTime(2026, 12, 7, 9), now),
  schedules: empty ? const [] : [amlodipin, metformin, oldVitamin],
  dosesOn: empty ? (_) => const [] : dosesOn,
  records: empty ? const [] : records,
  questions: questions,
);

Map<String, dynamic> aiReply({List<String> needsCheck = const []}) => {
  'kepatuhan': 'Selama dua minggu, 39 dari 41 dosis diminum. Metformin malam terlewat dua kali di hari Sabtu.',
  'tren': 'Tensi turun dari 150/95 menjadi 135/85. Gula darah dari 130 menjadi 118.',
  'keluhan': ['10 Des: pusing pagi hari'],
  'pertanyaan_untuk_dokter': ['Apakah pusing pagi hari berhubungan dengan obat?', 'Apakah tensi saya sudah sesuai target?'],
  'perlu_dicek': needsCheck,
};

void main() {
  group('Periode laporan (AI-4)', () {
    test('sejak kontrol terakhir, paling lama 30 hari', () {
      final sinceLast = ReportPeriod.since(DateTime(2026, 12, 7, 9), now);
      expect((sinceLast.start, sinceLast.end), (DateTime(2026, 12, 8), DateTime(2026, 12, 21)));
      expect(sinceLast.days, hasLength(14));
      expect(sinceLast.label, '8–21 Des 2026');

      final firstTime = ReportPeriod.since(null, now);
      expect(firstTime.start, DateTime(2026, 11, 22));
      expect(firstTime.days, hasLength(30));
      expect(firstTime.label, '22 Nov – 21 Des 2026');

      expect(ReportPeriod.since(DateTime(2026, 8, 1), now).start, DateTime(2026, 11, 22));
      final today = ReportPeriod.since(DateTime(2026, 12, 21, 8), now);
      expect((today.start, today.end), (DateTime(2026, 12, 21), DateTime(2026, 12, 21)));
    });
  });

  group('Data laporan dihitung aplikasi', () {
    test('kepatuhan, obat, tensi, gula darah, keluhan, dan pertanyaan', () {
      final data = sampleData([question('q1', 'Apakah pusing pagi ada hubungannya dengan obat?')]);

      // 14 hari × 3 dosis = 42; malam ini belum selesai; 2 Sabtu terlewat.
      expect((data.taken, data.total, data.percent), (39, 41, 95));
      expect(data.medicines.map((m) => m.name), ['Amlodipin 5 mg', 'Metformin 500 mg']);
      expect(data.medicines.last.rule, '1 tablet, 2x sehari (07.00, 19.00), sesudah makan');

      final bp = data.bloodPressureStats!;
      expect(bp.count, 3);
      expect(bp.average, '142/90');
      expect((bp.first.value, bp.last.value), ('150/95', '135/85'));
      expect((bp.highest.value, bp.highest.date), ('150/95', DateTime(2026, 12, 8)));
      expect(bp.lowest.value, '135/85');

      final gd = data.sugarStats!;
      expect((gd.count, gd.average, gd.highest.value, gd.lowest.value), (2, '124', '130', '118'));

      expect(data.complaints.map((c) => c.text.length), [16, 200]);
      expect(data.isEmpty, isFalse);
      expect(sampleData(const [], empty: true).isEmpty, isTrue);
    });

    test('masukan AI sesuai batas Edge Function dan tanpa nama pasien', () {
      final data = sampleData([
        for (var i = 0; i < 12; i++) question('q$i', 'Pertanyaan nomor $i untuk dokter', day: 10 + i % 5),
      ]);
      final input = data.toAiInput();

      expect(input['periode'], {'mulai': '2026-12-08', 'selesai': '2026-12-21'});
      expect(input['kepatuhan'], {'diminum': 39, 'total': 41});
      expect((input['obat'] as List).first, {'nama': 'Amlodipin 5 mg', 'aturan': '1 tablet, 1x sehari (07.00), sesudah makan'});
      expect(input['tensi'], [
        {'tanggal': '2026-12-08', 'sistolik': 150, 'diastolik': 95},
        {'tanggal': '2026-12-14', 'sistolik': 142, 'diastolik': 90},
        {'tanggal': '2026-12-20', 'sistolik': 135, 'diastolik': 85},
      ]);
      expect(input['gula_darah'], hasLength(2));
      expect((input['keluhan'] as List).last['isi'], hasLength(200));
      expect(input['pertanyaan'], hasLength(10));
      expect(jsonEncode(input), isNot(contains('Siti')));
    });
  });

  group('Laporan tersimpan', () {
    test('angka dari aplikasi, kalimat dari AI, lalu terbaca kembali', () {
      final data = sampleData([question('q1', 'Apakah pusing pagi ada hubungannya dengan obat?')]);
      final report = DoctorReport.fromAi(
        controlId: visit.id,
        patientId: patientId,
        data: data,
        result: aiReply(needsCheck: ['Angka 25 tidak ada di data.']),
        now: now,
      );
      expect((report.taken, report.total, report.percent), (39, 41, 95));
      expect(report.bloodPressure!.average, '142/90');
      expect(report.questions, hasLength(2));
      expect(report.questionIds, {'q1'});
      expect(report.extraQuestions([question('q1', 'a'), question('q2', 'b', by: familyId)]).single.id, 'q2');

      final row = report.toRow();
      expect(row['period_start'], '2026-12-08');
      expect(row['doses_total'], 41);
      final fromRow = DoctorReport.fromRow({...jsonDecode(jsonEncode(row)) as Map<String, dynamic>});
      final fromJson = DoctorReport.fromJson(jsonDecode(jsonEncode(report.toJson())) as Map<String, dynamic>);
      for (final back in [fromRow, fromJson]) {
        expect(back.period, report.period);
        expect(back.trendText, report.trendText);
        expect(back.bloodPressure!.highest.date, DateTime(2026, 12, 8));
        expect(back.sugar!.average, '124');
        expect(back.medicines.map((m) => m.rule), report.medicines.map((m) => m.rule));
        expect(back.questionIds, {'q1'});
        expect(back.needsCheck, ['Angka 25 tidak ada di data.']);
      }
    });

    test('tanpa AI: kalimat dari data saja', () {
      final report = DoctorReport.withoutAi(controlId: visit.id, patientId: patientId, data: sampleData(const []), now: now);
      expect(report.fromAi, isFalse);
      expect(report.adherenceText, 'Diminum 39 dari 41 dosis (95%).');
      expect(report.trendText, contains('Tensi: 3 catatan, rata-rata 142/90 mmHg, dari 150/95 (8 Des 2026)'));
      expect(report.complaints.first, '10 Des 2026: pusing pagi hari');
    });
  });

  group('PDF laporan', () {
    test('tanda baca di luar Latin-1 diganti', () {
      expect(pdfSafe('Tensi turun – dari “150/95” … ≥ 140 💊'), 'Tensi turun - dari "150/95" ... >= 140 ');
      expect(pdfSafe('Kafé · 5 mg'), 'Kafé · 5 mg');
    });

    test('PDF dibuat dengan nama pasien dan pertanyaan tambahan', () async {
      final report = DoctorReport.fromAi(
        controlId: visit.id,
        patientId: patientId,
        data: sampleData([question('q1', 'Apakah pusing pagi ada hubungannya dengan obat?')]),
        result: {...aiReply(), 'tren': 'Tensi turun – dari “150/95” menjadi 135/85 … 👍'},
        now: now,
      );
      final bytes = await buildDoctorReportPdf(
        report: report,
        patientName: 'Ibu Siti Aminah',
        visit: visit,
        extraQuestions: [question('q2', 'Perlu cek kolesterol?', by: familyId)],
      );
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(bytes.length, greaterThan(1000));
      expect(doctorReportFilename(visit), 'laporan-dokter-2026-12-23.pdf');
    });
  });

  group('DoctorReportService', () {
    late FakeReportRemote remote;
    late List<Map<String, dynamic>> aiInputs;
    late Future<Map<String, dynamic>> Function() reply;
    late int refreshes;
    var empty = false;

    DoctorReportService newService() => DoctorReportService(
      ai: AiService(
        call: (feature, input) async {
          expect(feature, 'laporan_dokter');
          aiInputs.add(input);
          return reply();
        },
      ),
      remote: remote,
      clock: () => now,
      data: (visit, questions, now) => sampleData(questions, empty: empty),
      refreshData: () async => refreshes++,
    );

    Future<DoctorReportService> ready({String? owner = patientId}) async {
      final service = newService();
      await service.init();
      await service.useAccount(owner);
      return service;
    }

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      remote = FakeReportRemote();
      aiInputs = [];
      reply = () async => aiReply();
      refreshes = 0;
      empty = false;
    });

    test('H-3: waktunya disiapkan', () async {
      final service = await ready();
      expect(service.isDue(visit), isTrue);
      expect(service.isDue(laterVisit), isFalse);
      expect(service.prepareDateOf(laterVisit), DateTime(2026, 12, 27));
      expect(service.isDue(visit.copyWith(done: true)), isFalse);
    });

    test('dibuat sekali lewat AI dengan pertanyaan terbaru, lalu disimpan', () async {
      remote.questions.add(question('q1', 'Apakah pusing pagi ada hubungannya dengan obat?'));
      final service = await ready();
      expect(service.stateOf(visit.id), isNull);

      await service.ensure(visit);
      final state = service.stateOf(visit.id)!;
      expect(state.status, ReportStatus.ready);
      expect(state.report!.questionIds, {'q1'});
      expect(aiInputs.single['pertanyaan'], ['Apakah pusing pagi ada hubungannya dengan obat?']);
      expect(jsonEncode(aiInputs.single), isNot(contains('Siti')));
      expect((refreshes, remote.inserts), (1, 1));

      await service.ensure(visit);
      expect(aiInputs, hasLength(1));

      final reopened = newService();
      await reopened.init();
      expect(reopened.stateOf(visit.id)!.status, ReportStatus.ready);
      expect(reopened.questionsOf(visit.id), hasLength(1));
    });

    test('laporan di server dipakai tanpa memanggil AI', () async {
      remote.reports[visit.id] = DoctorReport.fromAi(
        controlId: visit.id,
        patientId: patientId,
        data: sampleData(const []),
        result: {...aiReply(), 'kepatuhan': 'Dibuat HP keluarga.'},
        now: now,
      );
      final service = await ready();
      await service.ensure(visit);
      expect(service.stateOf(visit.id)!.report!.adherenceText, 'Dibuat HP keluarga.');
      expect((aiInputs.length, refreshes), (0, 0));
    });

    test('HP lain lebih dulu menyimpan: laporan itu yang dipakai', () async {
      remote.savedByOtherDevice = DoctorReport.fromAi(
        controlId: visit.id,
        patientId: patientId,
        data: sampleData(const []),
        result: {...aiReply(), 'kepatuhan': 'Versi HP pasien.'},
        now: now,
      );
      final service = await ready();
      await service.ensure(visit);
      expect(service.stateOf(visit.id)!.report!.adherenceText, 'Versi HP pasien.');
    });

    test('dipanggil bersamaan: AI tetap dipanggil sekali', () async {
      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      final service = await ready();
      final first = service.ensure(visit);
      final second = service.ensure(visit);
      await pumpEventQueue();
      expect(service.stateOf(visit.id)!.status, ReportStatus.generating);
      answer.complete(aiReply());
      await Future.wait([first, second]);
      expect((aiInputs.length, remote.inserts), (1, 1));
    });

    test('tidak ada catatan: AI tidak dipanggil', () async {
      empty = true;
      final service = await ready();
      await service.ensure(visit);
      expect(service.stateOf(visit.id)!.status, ReportStatus.noData);
      expect(aiInputs, isEmpty);
    });

    test('AI gagal: ada laporan tanpa AI dan bisa dicoba lagi', () async {
      reply = () async => throw const AiException('Kuota AI hari ini sudah habis. Silakan isi secara manual.');
      final service = await ready();
      await service.ensure(visit);
      final failed = service.stateOf(visit.id)!;
      expect(failed.status, ReportStatus.failed);
      expect(failed.error, 'Kuota AI hari ini sudah habis. Silakan isi secara manual.');
      expect(failed.fallback!.fromAi, isFalse);
      expect(failed.fallback!.total, 41);
      expect(remote.inserts, 0);

      await service.ensure(visit);
      expect(aiInputs, hasLength(1));

      reply = () async => aiReply();
      await service.retry(visit);
      expect(service.stateOf(visit.id)!.status, ReportStatus.ready);
    });

    test('perbarui laporan: yang lama tetap dipakai sampai yang baru jadi', () async {
      final service = await ready();
      await service.ensure(visit);
      expect(await service.addQuestion(visit, 'Perlu cek kolesterol?'), isNull);
      final added = service.questionsOf(visit.id).single;
      expect(service.stateOf(visit.id)!.report!.extraQuestions(service.questionsOf(visit.id)).single.id, added.id);

      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      final update = service.regenerate(visit);
      await pumpEventQueue();
      expect(service.isUpdating(visit.id), isTrue);
      expect(service.stateOf(visit.id)!.report!.adherenceText, startsWith('Selama dua minggu'));

      answer.complete({...aiReply(), 'kepatuhan': 'Versi terbaru.'});
      expect(await update, isNull);
      expect(service.isUpdating(visit.id), isFalse);
      final report = service.stateOf(visit.id)!.report!;
      expect(report.adherenceText, 'Versi terbaru.');
      expect(report.questionIds, contains(added.id));
      expect(remote.replaces, 1);
      expect(aiInputs.last['pertanyaan'], ['Perlu cek kolesterol?']);

      reply = () async => throw const AiException('AI sedang sibuk. Coba lagi beberapa saat lagi.');
      expect(await service.regenerate(visit), 'AI sedang sibuk. Coba lagi beberapa saat lagi.');
      expect(service.stateOf(visit.id)!.report!.adherenceText, 'Versi terbaru.');
    });

    test('pertanyaan: diperiksa, butuh internet, dan hanya penulis atau pasien yang menghapus', () async {
      final service = await ready(owner: familyId);
      expect(await service.addQuestion(visit, '   '), 'Tulis pertanyaannya dulu.');
      expect(await service.addQuestion(visit, 'a' * 301), startsWith('Pertanyaan terlalu panjang'));
      expect(await service.addQuestion(visit, '  Perlu   cek kolesterol? '), isNull);
      final mine = service.questionsOf(visit.id).single;
      expect((mine.text, mine.createdBy, mine.fromFamily), ('Perlu cek kolesterol?', familyId, true));

      remote.questions.add(question('dari-pasien', 'Boleh ganti jam minum?'));
      await service.loadQuestions(visit.id);
      final fromPatient = service.questionsOf(visit.id).firstWhere((q) => q.id == 'dari-pasien');
      expect(service.canDelete(mine), isTrue);
      expect(service.canDelete(fromPatient), isFalse);

      remote.offline = true;
      expect(await service.addQuestion(visit, 'Pertanyaan lain'), DoctorReportService.offlineMessage);
      expect(await service.removeQuestion(mine), DoctorReportService.offlineMessage);
      remote.offline = false;
      expect(await service.removeQuestion(mine), isNull);
      expect(service.questionsOf(visit.id).map((q) => q.id), ['dari-pasien']);
    });

    test('laporan dan pertanyaan akun lain tidak terbawa', () async {
      final service = await ready();
      await service.ensure(visit);
      await service.addQuestion(visit, 'Perlu cek kolesterol?');
      await service.useAccount('akun-lain');
      expect(service.stateOf(visit.id), isNull);
      expect(service.questionsOf(visit.id), isEmpty);
    });

    test('server belum siap: laporan tetap dibuat di HP', () async {
      final service = await ready();
      remote.offline = true;
      await service.ensure(visit);
      expect(service.stateOf(visit.id)!.status, ReportStatus.ready);
    });
  });

  group('Kartu dan halaman laporan', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<DoctorReportService> serviceWith(Future<Map<String, dynamic>> Function() reply) async {
      final service = DoctorReportService(
        ai: AiService(call: (_, input) => reply()),
        remote: FakeReportRemote(),
        clock: () => now,
        data: (visit, questions, now) => sampleData(questions),
        refreshData: () async {},
      );
      await service.init();
      await service.useAccount(patientId);
      return service;
    }

    Future<void> showCard(WidgetTester tester, DoctorReportService service, ControlVisit visit, {PdfSharer? sharer}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                DoctorReportCard(
                  patient: patient,
                  visit: visit,
                  service: service,
                  sharer: sharer ?? (bytes, name) async {},
                ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('sebelum H-3: disiapkan manual, lalu dibuka dan dibagikan', (tester) async {
      final answer = Completer<Map<String, dynamic>>();
      final service = await serviceWith(() => answer.future);
      final shared = <(Uint8List, String)>[];
      await showCard(tester, service, laterVisit, sharer: (bytes, name) async => shared.add((bytes, name)));

      expect(find.text('Disiapkan otomatis mulai 27 Des 2026 (H-3) dari catatan sejak kontrol terakhir.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('doctor-report-prepare')));
      await tester.pump();
      await tester.pump();
      expect(find.text('AI sedang menyusun laporan. Biasanya beberapa detik.'), findsOneWidget);

      answer.complete(aiReply(needsCheck: ['Angka 25 tidak ada di data. Periksa kembali kalimatnya.']));
      await tester.pumpAndSettle();
      expect(find.text('Laporan siap · catatan 8–21 Des 2026'), findsOneWidget);

      await tester.tap(find.byKey(const Key('doctor-report-open')));
      await tester.pumpAndSettle();
      expect(find.text('Ibu Siti Aminah'), findsOneWidget);
      expect(find.byKey(const Key('doctor-report-adherence')), findsOneWidget);
      expect(find.text('39 dari 41 dosis diminum'), findsOneWidget);
      expect(find.text('95%'), findsOneWidget);
      expect(find.text('Periksa lagi sebelum dibagikan'), findsOneWidget);
      // Halaman bisa digulir; bagian bawah baru dibangun saat terlihat.
      await tester.scrollUntilVisible(find.text('Tensi · rata-rata 142/90 mmHg'), 200);
      await tester.scrollUntilVisible(find.text('Apakah pusing pagi hari berhubungan dengan obat?'), 200);

      await tester.scrollUntilVisible(find.byKey(const Key('doctor-report-share')), 200);
      await tester.tap(find.byKey(const Key('doctor-report-share')));
      await tester.runAsync(() => pumpEventQueue(times: 50));
      await tester.pumpAndSettle();
      expect(shared.single.$2, 'laporan-dokter-2026-12-30.pdf');
      expect(latin1.decode(shared.single.$1.sublist(0, 5)), '%PDF-');
    });

    testWidgets('H-2: disiapkan otomatis; pertanyaan baru ditandai tambahan', (tester) async {
      final service = await serviceWith(() async => aiReply());
      await showCard(tester, service, visit);
      await tester.pumpAndSettle();
      expect(find.text('Laporan siap · catatan 8–21 Des 2026'), findsOneWidget);

      await tester.tap(find.byKey(const Key('doctor-question-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('doctor-question-field')), 'Perlu cek kolesterol?');
      await tester.tap(find.byKey(const Key('doctor-question-save')));
      await tester.pumpAndSettle();
      expect(find.text('Perlu cek kolesterol?'), findsOneWidget);
      expect(find.text('ditambahkan setelah laporan dibuat'), findsOneWidget);
      expect(find.text('Pertanyaan untuk dokter (1)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('doctor-report-open')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Perlu cek kolesterol?'), 200);
      expect(find.text('Tambahan'), findsOneWidget);
    });

    testWidgets('AI gagal: pesan, Coba lagi, dan laporan tanpa AI', (tester) async {
      var calls = 0;
      final service = await serviceWith(() async {
        calls++;
        if (calls == 1) throw const AiException('AI sedang sibuk. Coba lagi beberapa saat lagi.');
        return aiReply();
      });
      await showCard(tester, service, visit);
      await tester.pumpAndSettle();
      expect(find.text('AI sedang sibuk. Coba lagi beberapa saat lagi.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('doctor-report-fallback')));
      await tester.pumpAndSettle();
      expect(find.textContaining('AI belum bisa menyusun kalimat laporan'), findsOneWidget);
      expect(find.text('Diminum 39 dari 41 dosis (95%).'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Laporan siap · catatan 8–21 Des 2026'), findsOneWidget);
    });
  });
}
