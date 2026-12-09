import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/control_visit.dart';
import 'package:rawat_bareng/services/control_remote.dart';
import 'package:rawat_bareng/services/control_service.dart';
import 'package:rawat_bareng/utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu: menyimpan jadwal di memori dan bisa dibuat offline.
class FakeControlRemote implements ControlRemote {
  final rows = <String, ControlVisit>{};
  final calls = <String>[];
  bool offline = false;

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  @override
  Future<List<ControlVisit>> fetchAll() async {
    _check();
    return rows.values.toList();
  }

  @override
  Future<void> insert(ControlVisit visit) async {
    _check();
    calls.add('insert ${visit.id}');
    rows[visit.id] = visit;
  }

  @override
  Future<void> update(ControlVisit visit) async {
    _check();
    calls.add('update ${visit.id}');
    rows[visit.id] = visit;
  }

  @override
  Future<void> delete(String visitId) async {
    _check();
    calls.add('delete $visitId');
    rows.remove(visitId);
  }

  @override
  Future<void> Function() watch(void Function() onChange) => () async {};
}

void main() {
  late FakeControlRemote remote;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    remote = FakeControlRemote();
  });

  Future<ControlService> connected(String userId) async {
    final service = ControlService(remote: remote);
    await service.init();
    await service.useAccount(userId);
    await service.refresh();
    return service;
  }

  ControlVisit visit(String id, {int inDays = 5, String? clinicId, String? clinicName}) => ControlVisit(
        id: id,
        patientId: 'pasien',
        date: dateOnly(DateTime.now()).add(Duration(days: inDays)),
        place: 'RSUD Kota',
        clinicId: clinicId,
        clinicName: clinicName,
      );

  test('baris Supabase terbaca, termasuk nama klinik pembuatnya', () {
    final row = visit('a').toRow();
    expect(row['visit_at'], endsWith('Z'));
    expect(row.containsKey('clinic_id'), isFalse); // diisi hanya oleh klinik

    final fromClinic = ControlVisit.fromRow({
      ...row,
      'clinic_id': 'c1',
      'clinics': {'name': 'Klinik Sehat Bersama'},
    });
    expect(fromClinic.date, visit('a').date);
    expect(fromClinic.fromClinic, isTrue);
    expect(fromClinic.clinicName, 'Klinik Sehat Bersama');
    expect(ControlVisit.fromJson(fromClinic.toJson()).clinicName, 'Klinik Sehat Bersama');

    expect(ControlVisit.fromRow({...row, 'clinics': null}).fromClinic, isFalse);
  });

  test('tersambung ke server: tanpa data demo', () async {
    final service = await connected('pasien');
    expect(service.nextOf('pasien'), isNull);
  });

  test('jadwal baru dikirim sebagai insert, ubahan sebagai update', () async {
    final service = await connected('pasien');
    expect(await service.save(visit('a')), isNull);
    expect(await service.setReferralReady(service.nextOf('pasien')!, true), isNull);
    expect(await service.markDone(service.nextOf('pasien')!), isNull);

    expect(remote.calls, ['insert a', 'update a', 'update a']);
    expect(remote.rows['a']!.referralReady, isTrue);
    expect(remote.rows['a']!.done, isTrue);
    expect(service.historyOf('pasien').single.id, 'a');
  });

  test('jadwal dari klinik tetap milik klinik setelah diubah pasien', () async {
    remote.rows['k'] = visit('k', clinicId: 'c1', clinicName: 'Klinik Sehat Bersama');
    final service = await connected('pasien');

    await service.markDone(service.nextOf('pasien')!);
    expect(remote.calls, ['update k']);
    final saved = service.historyOf('pasien').single;
    expect(saved.clinicId, 'c1');
    expect(saved.clinicName, 'Klinik Sehat Bersama');
  });

  test('offline: perubahan ditolak dan jadwal di HP tidak berubah', () async {
    final service = await connected('pasien');
    await service.save(visit('a'));
    remote.offline = true;

    expect(await service.markDone(service.nextOf('pasien')!), ControlService.offlineMessage);
    expect(await service.save(visit('b', inDays: 2)), ControlService.offlineMessage);
    expect(await service.delete(service.nextOf('pasien')!), ControlService.offlineMessage);
    expect(service.upcomingOf('pasien').map((v) => v.id), ['a']);
    expect(service.nextOf('pasien')!.done, isFalse);
  });

  test('offline saat dibuka: salinan di HP tetap tampil', () async {
    final first = await connected('pasien');
    await first.save(visit('a'));

    remote.offline = true;
    final reopened = await connected('pasien');
    expect(reopened.nextOf('pasien')?.id, 'a');
  });

  test('jadwal yang dibuat klinik masuk saat diambil ulang', () async {
    final service = await connected('pasien');
    var notified = 0;
    service.addListener(() => notified++);

    remote.rows['k'] = visit('k', inDays: 3, clinicId: 'c1', clinicName: 'Klinik Sehat Bersama');
    await service.refresh();
    expect(service.nextOf('pasien')!.fromClinic, isTrue);
    expect(notified, 1);

    await service.refresh(); // tidak ada perubahan, layar tidak perlu digambar ulang
    expect(notified, 1);
  });

  test('ganti akun: jadwal akun lama tidak terbawa', () async {
    final service = await connected('pasien');
    await service.save(visit('a'));

    remote.rows.clear();
    await service.useAccount('orang-lain');
    await service.refresh();
    expect(service.nextOf('pasien'), isNull);
  });
}
