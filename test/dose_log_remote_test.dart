import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/dose_log.dart';
import 'package:rawat_bareng/services/dose_log_remote.dart';
import 'package:rawat_bareng/services/dose_log_service.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu: menyimpan catatan di memori dan bisa dibuat offline.
class FakeDoseLogRemote implements DoseLogRemote {
  final rows = <String, DoseLog>{};
  bool offline = false;
  int uploads = 0;

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  @override
  Future<List<DoseLog>> fetchSince(DateTime since) async {
    _check();
    return rows.values.where((log) => !log.time.isBefore(since)).toList();
  }

  @override
  Future<void> upsert(List<DoseLog> logs) async {
    _check();
    uploads++;
    for (final log in logs) {
      rows[log.doseKey] = log;
    }
  }

  @override
  Future<void> Function() watch(void Function() onChange) => () async {};
}

void main() {
  // Jadwal demo D2: Siti minum Amlodipin 07.00 dan Metformin 07.00 + 19.00.
  final now = DateTime(2026, 5, 10, 7, 30);
  late MedicationScheduleService schedules;
  late FakeDoseLogRemote remote;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    schedules = MedicationScheduleService(clock: () => now);
    await schedules.init();
    remote = FakeDoseLogRemote();
  });

  Future<DoseLogService> connected(String userId) async {
    final service = DoseLogService(schedules: schedules, clock: () => now, remote: remote);
    await service.init();
    await service.useAccount(userId);
    await service.refresh();
    return service;
  }

  /// Tunggu pengiriman di latar belakang selesai.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('baris Supabase memakai UTC dan kembali ke waktu HP', () {
    final log = DoseLog(
      doseKey: 'sch-1|2026-05-10|07:00',
      patientId: 'p',
      status: DoseStatus.sudah,
      time: DateTime(2026, 5, 10, 7, 5),
    );
    final row = log.toRow();
    expect(row['answered_at'], endsWith('Z'));
    expect(row['dose_key'], 'sch-1|2026-05-10|07:00');

    final back = DoseLog.fromRow(row);
    expect(back.time, DateTime(2026, 5, 10, 7, 5));
    expect(back.time.isUtc, isFalse);
    expect(back.status, DoseStatus.sudah);
  });

  test('tersambung ke server: tanpa riwayat demo', () async {
    final service = await connected(DemoIds.siti);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    for (final dose in schedules.dosesOn(DemoIds.siti, yesterday)) {
      expect(service.logOf(dose.doseKey), isNull);
    }
    expect(service.adherenceOf(DemoIds.siti).taken, 0);
  });

  test('jawaban langsung tampil dan terkirim ke server', () async {
    final service = await connected(DemoIds.siti);
    final dose = schedules.dosesOn(DemoIds.siti, now).first;

    await service.record(dose, DoseStatus.sudah);
    expect(service.statusOf(dose), DoseStatus.sudah);
    await settle();
    expect(remote.rows[dose.doseKey]?.status, DoseStatus.sudah);
    expect(service.pendingCount, 0);
  });

  test('offline: jawaban tetap tersimpan, dikirim saat online lagi', () async {
    final service = await connected(DemoIds.siti);
    final dose = schedules.dosesOn(DemoIds.siti, now).first;
    remote.offline = true;

    await service.record(dose, DoseStatus.sudah);
    await settle();
    expect(service.statusOf(dose), DoseStatus.sudah);
    expect(service.pendingCount, 1);
    expect(remote.rows, isEmpty);

    // Aplikasi ditutup lalu dibuka lagi masih offline: antrean tidak hilang.
    final reopened = await connected(DemoIds.siti);
    expect(reopened.pendingCount, 1);
    expect(reopened.statusOf(dose), DoseStatus.sudah);

    remote.offline = false;
    await reopened.refresh();
    expect(remote.rows[dose.doseKey]?.status, DoseStatus.sudah);
    expect(reopened.pendingCount, 0);
  });

  test('jawaban yang belum terkirim tidak tertimpa isi server yang lama', () async {
    final service = await connected(DemoIds.siti);
    final dose = schedules.dosesOn(DemoIds.siti, now).first;
    remote.rows[dose.doseKey] = DoseLog(
      doseKey: dose.doseKey,
      patientId: DemoIds.siti,
      status: DoseStatus.ditunda,
      time: now.subtract(const Duration(minutes: 20)),
    );
    remote.offline = true;
    await service.record(dose, DoseStatus.sudah);

    // Hanya pengambilan yang berhasil, pengiriman masih gagal.
    remote.offline = false;
    final uploadsBefore = remote.uploads;
    remote.offline = true;
    await service.refresh();
    expect(remote.uploads, uploadsBefore);
    expect(service.statusOf(dose), DoseStatus.sudah);
  });

  test('keluarga melihat catatan pasien, tapi tidak mengirim atas nama pasien', () async {
    final dose = schedules.dosesOn(DemoIds.siti, now).first;
    remote.rows[dose.doseKey] = DoseLog(
      doseKey: dose.doseKey,
      patientId: DemoIds.siti,
      status: DoseStatus.sudah,
      time: now,
    );
    final family = await connected(DemoIds.rina);
    expect(family.statusOf(dose), DoseStatus.sudah);

    await family.markMissed(schedules.dosesOn(DemoIds.siti, now).last.doseKey, DemoIds.siti);
    await settle();
    expect(family.pendingCount, 0);
    expect(remote.rows, hasLength(1));
  });

  test('ganti akun: catatan akun lama tidak terbawa', () async {
    final service = await connected(DemoIds.siti);
    final dose = schedules.dosesOn(DemoIds.siti, now).first;
    await service.record(dose, DoseStatus.sudah);
    await settle();

    remote.rows.clear(); // akun baru tidak boleh melihat catatan Siti
    await service.useAccount(DemoIds.budi);
    await service.refresh();
    expect(service.logOf(dose.doseKey), isNull);
  });
}
