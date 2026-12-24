import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/models/weekly_summary.dart';
import 'package:rawat_bareng/screens/family/weekly_summary_sheet.dart';
import 'package:rawat_bareng/services/ai_service.dart';
import 'package:rawat_bareng/services/weekly_summary_remote.dart';
import 'package:rawat_bareng/services/weekly_summary_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu untuk tabel `weekly_summaries`.
class FakeSummaryRemote implements WeeklySummaryRemote {
  final rows = <String, WeeklySummary>{};
  bool failFetch = false;
  bool failInsert = false;
  int fetches = 0;
  int inserts = 0;

  /// Ringkasan yang disimpan HP lain tepat sebelum HP ini menyimpan.
  WeeklySummary? savedByOtherDevice;

  @override
  Future<WeeklySummary?> fetch(String patientId, WeekPeriod period) async {
    fetches++;
    if (failFetch) throw Exception('relation "weekly_summaries" does not exist');
    return rows[summaryKey(patientId, period)];
  }

  @override
  Future<WeeklySummary> insert(WeeklySummary summary) async {
    inserts++;
    if (failInsert) throw Exception('tidak ada internet');
    final other = savedByOtherDevice;
    if (other != null) rows[other.key] = other;
    return rows.putIfAbsent(summary.key, () => summary);
  }
}

const patientId = 'pasien-siti';
final patient = AppUser(id: patientId, name: 'Ibu Siti Aminah', email: 'siti@contoh.id', role: Role.pasien);

MedicationSchedule schedule(String id, String name, List<MedicationTime> times) => MedicationSchedule(
  id: id,
  patientId: patientId,
  medicineId: 'med-$id',
  medicineName: name,
  strength: name == 'Amlodipin' ? '5 mg' : '500 mg',
  times: times,
  startDate: DateTime(2026, 12, 1),
  endDate: DateTime(2026, 12, 31),
  instruction: 'Sesudah makan',
);

final amlodipin = schedule('amlo', 'Amlodipin', const [MedicationTime(7, 0)]);
final metformin = schedule('metf', 'Metformin', const [MedicationTime(7, 0), MedicationTime(19, 0)]);

/// Minggu 7–13 Des 2026: Metformin malam terlewat hari Sabtu dan dilewati
/// hari Minggu; Amlodipin hari Minggu belum dijawab (belum selesai).
List<Dose> dosesOn(DateTime day) => [
  for (final s in [amlodipin, metformin])
    for (final t in s.times)
      Dose(
        ScheduledDose(schedule: s, time: DateTime(day.year, day.month, day.day, t.hour, t.minute)),
        status: switch ((s.id, day.weekday, t.hour)) {
          ('metf', DateTime.saturday, 19) => DoseStatus.terlewat,
          ('metf', DateTime.sunday, 19) => DoseStatus.dilewati,
          ('amlo', DateTime.sunday, _) => DoseStatus.ditunda,
          _ => DoseStatus.sudah,
        },
      ),
];

final week = WeekPeriod(DateTime(2026, 12, 7));

WeeklyDigest sampleDigest(WeekPeriod period, {bool empty = false}) =>
    WeeklyDigest.build(period: period, dosesOn: empty ? (_) => const [] : dosesOn);

Map<String, dynamic> aiReply({List<String> needsCheck = const []}) => {
  'ringkasan': 'Minggu ini Ibu minum 18 dari 20 dosis. Obat malam terlewat di akhir pekan.',
  'saran': ['Majukan pengingat obat malam ke pukul 18.30.'],
  'angka': {'diminum': 18, 'total': 20, 'terlewat': 2, 'ditunda': 0, 'persen_diminum': 90},
  'perlu_dicek': needsCheck,
};

void main() {
  group('Periode mingguan (AI-3)', () {
    test('7 hari terakhir sampai kemarin, bergeser setiap hari', () {
      final kamis = WeekPeriod.latest(DateTime(2026, 12, 24, 13, 1));
      expect(kamis.label, '17–23 Des 2026');
      expect(kamis.days, hasLength(7));
      expect(kamis.summaryDay, DateTime(2026, 12, 24));

      expect(WeekPeriod.latest(DateTime(2026, 12, 24, 23, 59)), kamis);
      expect(WeekPeriod.latest(DateTime(2026, 12, 25)).label, '18–24 Des 2026');
      expect(WeekPeriod.latest(DateTime(2027, 1, 3, 8)).label, '27 Des 2026 – 2 Jan 2027');
    });

    test('label periode', () {
      expect(week.label, '7–13 Des 2026');
      expect(WeekPeriod(DateTime(2026, 11, 30)).label, '30 Nov – 6 Des 2026');
      expect(WeekPeriod(DateTime(2025, 12, 29)).label, '29 Des 2025 – 4 Jan 2026');
      expect(week.startKey, '2026-12-07');
    });
  });

  group('Angka seminggu dihitung aplikasi', () {
    test('hanya dosis yang sudah selesai yang dihitung', () {
      final digest = WeeklyDigest.build(
        period: week,
        dosesOn: dosesOn,
        stocks: [(name: 'Metformin 500 mg', days: 12), (name: 'Amlodipin 5 mg', days: 4)],
        complaints: [
          (time: DateTime(2026, 12, 6, 8), text: 'minggu sebelumnya'),
          (time: DateTime(2026, 12, 10, 8), text: 'pusing pagi hari'),
          (time: DateTime(2026, 12, 13, 23, 59), text: 'lemas'),
        ],
        nextControl: DateTime(2026, 12, 20, 9),
      );

      // 21 dosis, 1 belum selesai → 20; 2 tidak diminum.
      expect(digest.total, 20);
      expect(digest.taken, 18);
      expect(digest.missed, 2);
      final metf = digest.medicines.firstWhere((m) => m.name == 'Metformin 500 mg');
      expect((metf.taken, metf.total), (12, 14));
      expect(metf.missedAt, ['Sabtu malam', 'Minggu malam']);
      final amlo = digest.medicines.firstWhere((m) => m.name == 'Amlodipin 5 mg');
      expect((amlo.taken, amlo.total), (6, 6));

      expect(digest.complaints.map((c) => c.text), ['pusing pagi hari', 'lemas']);
      expect(digest.stocks.first.name, 'Amlodipin 5 mg');
      expect(digest.nextControl, DateTime(2026, 12, 20));
    });

    test('masukan AI tanpa nama pasien dan sesuai batas Edge Function', () {
      final digest = WeeklyDigest.build(
        period: week,
        dosesOn: dosesOn,
        complaints: [(time: DateTime(2026, 12, 11, 9), text: 'x' * 250)],
        nextControl: DateTime(2026, 12, 5),
      );
      final input = digest.toAiInput(greetingFor(patient.name));

      expect(input['sapaan'], 'Ibu');
      expect(input['periode'], {'mulai': '2026-12-07', 'selesai': '2026-12-13'});
      expect(input['dibuat'], '2026-12-14');
      expect(input['dosis'], {'diminum': 18, 'total': 20, 'terlewat': 2});
      expect((input['keluhan'] as List).single['isi'], hasLength(200));
      // Kontrol yang sudah lewat tidak dikirim.
      expect(input.containsKey('kontrol_berikutnya'), isFalse);
      expect(jsonEncode(input), isNot(contains('Siti')));
    });

    test('sapaan dari gelar di nama', () {
      expect(greetingFor('Ibu Siti Aminah'), 'Ibu');
      expect(greetingFor('Bu Ani'), 'Ibu');
      expect(greetingFor('Pak Budi Santoso'), 'Bapak');
      expect(greetingFor('Nenek Ijah'), 'Nenek');
      expect(greetingFor('Rina Wulandari'), 'Pasien');
      expect(greetingFor(''), 'Pasien');
    });

    test('ringkasan tersimpan dan terbaca kembali', () {
      final summary = WeeklySummary.fromAi(
        patientId: patientId,
        digest: sampleDigest(week),
        result: aiReply(needsCheck: ['Angka 25 tidak ada di data.']),
        now: DateTime(2026, 12, 14, 8),
      );
      expect(summary.percent, 90);
      expect(summary.missed, 2);

      final row = summary.toRow();
      expect(row['week_start'], '2026-12-07');
      expect(row['week_end'], '2026-12-13');
      expect(row['doses_taken'], 18);

      final back = WeeklySummary.fromJson(jsonDecode(jsonEncode(summary.toJson())) as Map<String, dynamic>);
      expect(back.key, summary.key);
      expect(back.text, summary.text);
      expect(back.suggestions, summary.suggestions);
      expect(back.needsCheck, ['Angka 25 tidak ada di data.']);
      expect(back.createdAt, summary.createdAt);
    });
  });

  group('WeeklySummaryService', () {
    late FakeSummaryRemote remote;
    late List<Map<String, dynamic>> aiInputs;
    late Future<Map<String, dynamic>> Function() reply;
    late int refreshes;
    var empty = false;

    WeeklySummaryService newService({DateTime? now}) => WeeklySummaryService(
      ai: AiService(
        call: (feature, input) async {
          expect(feature, 'ringkasan_mingguan');
          aiInputs.add(input);
          return reply();
        },
      ),
      remote: remote,
      clock: () => now ?? DateTime(2026, 12, 14, 9),
      digest: (id, period, now) => sampleDigest(period, empty: empty),
      refreshData: () async => refreshes++,
    );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      remote = FakeSummaryRemote();
      aiInputs = [];
      reply = () async => aiReply();
      refreshes = 0;
      empty = false;
    });

    test('dibuat sekali lewat AI, lalu disimpan di server dan di HP', () async {
      final service = newService();
      await service.init();
      expect(service.stateOf(patientId), isNull);

      await service.ensure(patientId, patient.name);
      final state = service.stateOf(patientId)!;
      expect(state.status, SummaryStatus.ready);
      expect(state.summary!.text, startsWith('Minggu ini Ibu minum 18 dari 20'));
      expect(state.summary!.period.start, DateTime(2026, 12, 7));
      expect(aiInputs.single['sapaan'], 'Ibu');
      expect(jsonEncode(aiInputs.single), isNot(contains('Siti')));
      expect(refreshes, 1);
      expect(remote.inserts, 1);
      expect(remote.rows, hasLength(1));

      // Dibuka lagi: tidak memanggil AI ataupun server.
      await service.ensure(patientId, patient.name);
      expect(aiInputs, hasLength(1));
      expect(remote.fetches, 1);

      // Aplikasi dibuka ulang: salinan HP langsung dipakai.
      final reopened = newService();
      await reopened.init();
      expect(reopened.stateOf(patientId)!.status, SummaryStatus.ready);
    });

    test('ringkasan yang sudah ada di server tidak dibuat ulang', () async {
      remote.rows[summaryKey(patientId, week)] = WeeklySummary.fromAi(
        patientId: patientId,
        digest: sampleDigest(week),
        result: {'ringkasan': 'Dibuat HP keluarga.', 'saran': []},
        now: DateTime(2026, 12, 14),
      );
      final service = newService();
      await service.init();
      await service.ensure(patientId, patient.name);

      expect(service.stateOf(patientId)!.summary!.text, 'Dibuat HP keluarga.');
      expect(aiInputs, isEmpty);
      expect(refreshes, 0);
    });

    test('HP lain lebih dulu menyimpan: ringkasan itu yang dipakai', () async {
      remote.savedByOtherDevice = WeeklySummary.fromAi(
        patientId: patientId,
        digest: sampleDigest(week),
        result: {'ringkasan': 'Versi HP pasien.', 'saran': []},
        now: DateTime(2026, 12, 14),
      );
      final service = newService();
      await service.init();
      await service.ensure(patientId, patient.name);

      expect(aiInputs, hasLength(1));
      expect(service.stateOf(patientId)!.summary!.text, 'Versi HP pasien.');
    });

    test('dipanggil bersamaan dari dua layar: AI tetap dipanggil sekali', () async {
      final answer = Completer<Map<String, dynamic>>();
      reply = () => answer.future;
      final service = newService();
      await service.init();

      final first = service.ensure(patientId, patient.name);
      final second = service.ensure(patientId, patient.name);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(service.stateOf(patientId)!.status, SummaryStatus.generating);

      answer.complete(aiReply());
      await Future.wait([first, second]);
      expect(aiInputs, hasLength(1));
      expect(remote.inserts, 1);
    });

    test('tidak ada dosis yang selesai: AI tidak dipanggil', () async {
      empty = true;
      final service = newService();
      await service.init();
      await service.ensure(patientId, patient.name);

      expect(service.stateOf(patientId)!.status, SummaryStatus.noData);
      expect(aiInputs, isEmpty);
    });

    test('AI gagal: pesan tampil, tidak dicoba ulang otomatis, bisa dicoba lagi', () async {
      reply = () async => throw const AiException('AI sedang sibuk. Coba lagi beberapa saat lagi.', code: 'AI_SIBUK');
      final service = newService();
      await service.init();
      await service.ensure(patientId, patient.name);

      final failed = service.stateOf(patientId)!;
      expect(failed.status, SummaryStatus.failed);
      expect(failed.error, 'AI sedang sibuk. Coba lagi beberapa saat lagi.');

      await service.ensure(patientId, patient.name);
      expect(aiInputs, hasLength(1));

      reply = () async => aiReply();
      await service.retry(patientId, patient.name);
      expect(aiInputs, hasLength(2));
      expect(service.stateOf(patientId)!.status, SummaryStatus.ready);
    });

    test('server belum siap: ringkasan tetap dibuat dan disimpan di HP', () async {
      remote
        ..failFetch = true
        ..failInsert = true;
      final service = newService();
      await service.init();
      await service.ensure(patientId, patient.name);

      expect(service.stateOf(patientId)!.status, SummaryStatus.ready);
      final reopened = newService();
      await reopened.init();
      expect(reopened.stateOf(patientId)!.status, SummaryStatus.ready);
    });

    test('ringkasan akun lain tidak terbawa', () async {
      final service = newService();
      await service.init();
      await service.useAccount('keluarga-1');
      await service.ensure(patientId, patient.name);
      expect(service.stateOf(patientId)!.status, SummaryStatus.ready);

      await service.useAccount('keluarga-2');
      expect(service.stateOf(patientId), isNull);
      final reopened = newService();
      await reopened.init();
      expect(reopened.stateOf(patientId), isNull);
    });

    test('hari berganti: ringkasan baru dibuat untuk periode yang bergeser', () async {
      var now = DateTime(2026, 12, 14, 23, 55);
      final service = WeeklySummaryService(
        ai: AiService(call: (_, input) async => aiReply()),
        remote: remote,
        clock: () => now,
        digest: (id, period, now) => sampleDigest(period),
        refreshData: () async {},
      );
      await service.init();
      await service.ensure(patientId, patient.name);
      expect(service.stateOf(patientId)!.period.start, DateTime(2026, 12, 7));

      now = DateTime(2026, 12, 15, 0, 5);
      expect(service.stateOf(patientId), isNull);
      await service.ensure(patientId, patient.name);
      expect(service.stateOf(patientId)!.period.start, DateTime(2026, 12, 8));
      expect(remote.rows, hasLength(2));
    });
  });

  group('Tampilan ringkasan di beranda keluarga', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('menunggu AI, lalu ringkasan bisa dibaca', (tester) async {
      final answer = Completer<Map<String, dynamic>>();
      final service = WeeklySummaryService(
        ai: AiService(call: (_, input) => answer.future),
        remote: FakeSummaryRemote(),
        clock: () => DateTime(2026, 12, 14, 9),
        digest: (id, period, now) => sampleDigest(period),
        refreshData: () async {},
      );
      await service.init();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WeeklySummaryBanner(patient: patient, service: service)),
        ),
      );
      await tester.pump();
      expect(find.text('AI sedang menyusun ringkasan 7–13 Des 2026…'), findsOneWidget);

      answer.complete(aiReply(needsCheck: ['Angka 25 tidak ada di data. Periksa kembali kalimatnya.']));
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan AI 7–13 Des 2026 siap'), findsOneWidget);

      await tester.tap(find.text('Baca'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Minggu ini Ibu minum 18 dari 20 dosis'), findsOneWidget);
      expect(find.text('18 dari 20 dosis diminum'), findsOneWidget);
      expect(find.text('90%'), findsOneWidget);
      expect(find.text('Periksa lagi'), findsOneWidget);
      expect(find.text('Majukan pengingat obat malam ke pukul 18.30.'), findsOneWidget);

      // Isi lembar bisa digulir di layar kecil.
      await tester.ensureVisible(find.text('Mengerti'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan AI'), findsNothing);
    });

    testWidgets('aplikasi dibuka lagi besoknya: ringkasan hari itu dibuat', (tester) async {
      var now = DateTime(2026, 12, 14, 9);
      final service = WeeklySummaryService(
        ai: AiService(call: (_, input) async => aiReply()),
        remote: FakeSummaryRemote(),
        clock: () => now,
        digest: (id, period, now) => sampleDigest(period),
        refreshData: () async {},
      );
      await service.init();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WeeklySummaryBanner(patient: patient, service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan AI 7–13 Des 2026 siap'), findsOneWidget);

      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      now = DateTime(2026, 12, 15, 9);
      for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan AI 8–14 Des 2026 siap'), findsOneWidget);
    });

    testWidgets('gagal: tombol Coba lagi memanggil AI lagi', (tester) async {
      var calls = 0;
      final service = WeeklySummaryService(
        ai: AiService(
          call: (_, input) async {
            calls++;
            if (calls == 1) throw const AiException('Kuota AI hari ini sudah habis. Silakan isi secara manual.');
            return aiReply();
          },
        ),
        remote: FakeSummaryRemote(),
        clock: () => DateTime(2026, 12, 14, 9),
        digest: (id, period, now) => sampleDigest(period),
        refreshData: () async {},
      );
      await service.init();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WeeklySummaryBanner(patient: patient, service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kuota AI hari ini sudah habis. Silakan isi secara manual.'), findsOneWidget);

      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Ringkasan AI 7–13 Des 2026 siap'), findsOneWidget);
    });

    testWidgets('tidak ada catatan minum di periode itu', (tester) async {
      final service = WeeklySummaryService(
        ai: AiService(call: (_, input) async => throw StateError('AI tidak boleh dipanggil')),
        remote: FakeSummaryRemote(),
        clock: () => DateTime(2026, 12, 14, 9),
        digest: (id, period, now) => sampleDigest(period, empty: true),
        refreshData: () async {},
      );
      await service.init();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WeeklySummaryBanner(patient: patient, service: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum ada catatan minum 7–13 Des 2026 untuk diringkas.'), findsOneWidget);
    });
  });
}
