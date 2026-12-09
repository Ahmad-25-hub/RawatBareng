import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/health_record.dart';
import 'package:rawat_bareng/services/health_record_remote.dart';
import 'package:rawat_bareng/services/health_record_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu: menyimpan catatan di memori, bisa offline atau menolak.
class FakeHealthRecordRemote implements HealthRecordRemote {
  final rows = <String, HealthRecord>{};
  bool offline = false;
  final rejected = <String>{};

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  @override
  Future<List<HealthRecord>> fetchSince(DateTime since) async {
    _check();
    return rows.values.where((r) => !r.time.isBefore(since)).toList();
  }

  @override
  Future<void> upsert(HealthRecord record) async {
    _check();
    if (rejected.contains(record.id)) throw ServerRejected('melanggar aturan');
    rows[record.id] = record;
  }

  @override
  Future<void> delete(String recordId) async {
    _check();
    rows.remove(recordId);
  }

  @override
  Future<void> Function() watch(void Function() onChange) => () async {};
}

void main() {
  late FakeHealthRecordRemote remote;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    remote = FakeHealthRecordRemote();
  });

  Future<HealthRecordService> connected(String userId) async {
    final service = HealthRecordService(remote: remote);
    await service.init();
    await service.useAccount(userId);
    await service.refresh();
    return service;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  HealthRecord tensi(String id, String patientId, int systolic) => HealthRecord(
        id: id,
        patientId: patientId,
        type: RecordType.tensi,
        time: DateTime.now().subtract(const Duration(hours: 1)),
        systolic: systolic,
        diastolic: 80,
      );

  test('baris Supabase memakai UTC dan kembali ke waktu HP', () {
    final record = HealthRecord(
      id: 'g',
      patientId: 'p',
      type: RecordType.gulaDarah,
      time: DateTime(2026, 5, 10, 6, 30),
      sugar: 115,
      note: 'Puasa',
    );
    final row = record.toRow();
    expect(row['type'], 'gulaDarah');
    expect(row['recorded_at'], endsWith('Z'));
    expect(row['systolic'], isNull);

    final back = HealthRecord.fromRow(row);
    expect(back.time, DateTime(2026, 5, 10, 6, 30));
    expect(back.valueText, '115');
    expect(back.note, 'Puasa');
  });

  test('tersambung ke server: tanpa data demo', () async {
    final service = await connected('pasien');
    expect(service.recordsOf('pasien'), isEmpty);
  });

  test('simpan, ubah, dan hapus terkirim ke server', () async {
    final service = await connected('pasien');

    await service.save(tensi('a', 'pasien', 130));
    await settle();
    expect(remote.rows['a']?.systolic, 130);

    await service.save(tensi('a', 'pasien', 145));
    await settle();
    expect(remote.rows['a']?.systolic, 145);

    await service.delete(service.recordsOf('pasien').single);
    await settle();
    expect(remote.rows, isEmpty);
    expect(service.pendingCount, 0);
  });

  test('offline: catatan dan penghapusan menunggu di antrean', () async {
    remote.rows['lama'] = tensi('lama', 'pasien', 120);
    final service = await connected('pasien');
    remote.offline = true;

    await service.save(tensi('baru', 'pasien', 150));
    await service.delete(service.recordsOf('pasien').firstWhere((r) => r.id == 'lama'));
    await settle();
    expect(service.recordsOf('pasien').map((r) => r.id), ['baru']);
    expect(service.pendingCount, 2);

    // Dibuka ulang, masih offline: antrean tetap ada.
    final reopened = await connected('pasien');
    expect(reopened.pendingCount, 2);

    // Online lagi: server menerima keduanya, dan "lama" tidak muncul kembali.
    remote.offline = false;
    await reopened.refresh();
    expect(remote.rows.keys, ['baru']);
    expect(reopened.recordsOf('pasien').map((r) => r.id), ['baru']);
    expect(reopened.pendingCount, 0);
  });

  test('catatan yang ditolak server tidak menyumbat antrean', () async {
    final service = await connected('pasien');
    remote.rejected.add('salah');

    await service.save(tensi('salah', 'pasien', 999));
    await service.save(tensi('benar', 'pasien', 130));
    await settle();
    await service.refresh();

    expect(service.pendingCount, 0);
    expect(remote.rows.keys, ['benar']);
    expect(service.recordsOf('pasien').map((r) => r.id), ['benar']);
  });

  test('keluarga melihat catatan pasien tapi tidak mengirim apa pun', () async {
    remote.rows['siti'] = tensi('siti', 'pasien', 140);
    final family = await connected('keluarga');
    expect(family.latestOf('pasien', RecordType.tensi)?.systolic, 140);

    await family.delete(family.recordsOf('pasien').single);
    await settle();
    expect(family.pendingCount, 0);
    expect(remote.rows, hasLength(1));
  });

  test('ganti akun: catatan akun lama tidak terbawa', () async {
    final service = await connected('pasien');
    await service.save(tensi('a', 'pasien', 130));
    await settle();

    remote.rows.clear();
    await service.useAccount('orang-lain');
    await service.refresh();
    expect(service.recordsOf('pasien'), isEmpty);
  });
}
