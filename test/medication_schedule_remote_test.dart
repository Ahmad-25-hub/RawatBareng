import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/medication_schedule_remote.dart';
import 'package:rawat_bareng/services/medication_schedule_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu: menyimpan jadwal di memori dan bisa dibuat gagal.
class FakeScheduleRemote implements MedicationScheduleRemote {
  final rows = <String, MedicationSchedule>{};
  bool offline = false;
  void Function()? listener;

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  @override
  Future<List<MedicationSchedule>> fetchAll() async {
    _check();
    return rows.values.toList();
  }

  @override
  Future<void> upsert(MedicationSchedule schedule) async {
    _check();
    rows[schedule.id] = schedule;
  }

  @override
  Future<void> delete(String scheduleId) async {
    _check();
    rows.remove(scheduleId);
  }

  @override
  Future<void> Function() watch(void Function() onChange) {
    listener = onChange;
    return () async => listener = null;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final today = DateTime(2026, 5, 10, 9, 0);

  MedicationSchedule schedule(String id, String patientId, {int hour = 7}) =>
      MedicationSchedule(
        id: id,
        patientId: patientId,
        medicineId: 'med-$id',
        medicineName: 'Obat $id',
        strength: '5 mg',
        times: [MedicationTime(hour, 0)],
        startDate: DateTime(2026, 5, 1),
        endDate: DateTime(2026, 5, 31),
        instruction: 'Sesudah makan',
      );

  Future<(MedicationScheduleService, FakeScheduleRemote)> connected(
    String userId,
  ) async {
    final remote = FakeScheduleRemote();
    final service = MedicationScheduleService(clock: () => today, remote: remote);
    await service.init();
    await service.useAccount(userId);
    await service.refresh();
    return (service, remote);
  }

  test('baris Supabase dibaca dan ditulis dengan tanggal yang sama', () {
    final original = schedule('a', 'pasien');
    final row = original.toRow();
    expect(row['patient_id'], 'pasien');
    expect(row['start_date'], '2026-05-01');
    expect(row['times'], [
      {'hour': 7, 'minute': 0},
    ]);

    final back = MedicationSchedule.fromRow(row);
    expect(back.startDate, DateTime(2026, 5, 1));
    expect(back.endDate, DateTime(2026, 5, 31));
    expect(back.timesLabel, '07.00');
  });

  test('tersambung ke server: tanpa data demo', () async {
    final service = MedicationScheduleService(
      clock: () => today,
      remote: FakeScheduleRemote(),
    );
    await service.init();
    expect(service.allSchedules, isEmpty);
  });

  test('pengingat hanya untuk jadwal sendiri, jadwal pasien tertaut tetap terlihat', () async {
    final remote = FakeScheduleRemote()
      ..rows['mine'] = schedule('mine', 'keluarga')
      ..rows['siti'] = schedule('siti', 'pasien');
    final service = MedicationScheduleService(clock: () => today, remote: remote);
    await service.init();
    await service.useAccount('keluarga');
    await service.refresh();

    expect(service.allSchedules.map((s) => s.id), ['mine']);
    expect(service.schedulesFor('pasien').single.id, 'siti');
  });

  test('menyimpan dan menghapus lewat server', () async {
    final (service, remote) = await connected('pasien');

    expect(await service.save(schedule('a', 'pasien')), isNull);
    expect(remote.rows.keys, ['a']);
    expect(service.allSchedules, hasLength(1));

    expect(await service.delete('a'), isTrue);
    expect(remote.rows, isEmpty);
    expect(service.allSchedules, isEmpty);
  });

  test('gagal ke server: jadwal di HP tidak berubah', () async {
    final (service, remote) = await connected('pasien');
    await service.save(schedule('a', 'pasien'));
    remote.offline = true;

    expect(await service.save(schedule('b', 'pasien')), contains('internet'));
    expect(await service.delete('a'), isFalse);
    expect(service.allSchedules.map((s) => s.id), ['a']);
  });

  test('offline saat dibuka: salinan di HP tetap dipakai untuk akun yang sama', () async {
    final (first, remote) = await connected('pasien');
    await first.save(schedule('a', 'pasien'));

    remote.offline = true;
    final reopened = MedicationScheduleService(clock: () => today, remote: remote);
    await reopened.init();
    await reopened.useAccount('pasien');
    await reopened.refresh();
    expect(reopened.allSchedules.map((s) => s.id), ['a']);
  });

  test('ganti akun: jadwal akun lama tidak terbawa', () async {
    final (service, remote) = await connected('pasien');
    await service.save(schedule('a', 'pasien'));

    remote.rows.clear(); // akun baru tidak bisa melihat jadwal pasien tadi
    await service.useAccount(null);
    expect(service.allSchedules, isEmpty);
    await service.useAccount('orang-lain');
    await service.refresh();
    expect(service.schedulesFor('pasien'), isEmpty);
  });

  test('perubahan dari HP lain masuk lewat realtime', () async {
    final (service, remote) = await connected('pasien');
    var notified = 0;
    service.addListener(() => notified++);

    remote.rows['dari-hp-lain'] = schedule('dari-hp-lain', 'pasien', hour: 19);
    remote.listener!();
    await Future<void>.delayed(Duration.zero);
    await service.refresh();

    expect(service.allSchedules.single.id, 'dari-hp-lain');
    expect(notified, 1);
  });
}
