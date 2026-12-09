import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/control_visit.dart';
import 'package:rawat_bareng/models/health_record.dart';
import 'package:rawat_bareng/services/control_service.dart';
import 'package:rawat_bareng/services/health_record_service.dart';
import 'package:rawat_bareng/utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ControlVisit visitIn(int days, {bool referralReady = false}) => ControlVisit(
        id: 'x',
        patientId: 'p',
        date: dateOnly(DateTime.now()).add(Duration(days: days)),
        place: 'RSUD',
        referralReady: referralReady,
      );

  group('Jadwal kontrol (D6)', () {
    test('pengingat rujukan muncul mulai H-7, kecuali rujukan sudah siap', () {
      expect(visitIn(8).needsReferralReminder, isFalse);
      expect(visitIn(7).needsReferralReminder, isTrue);
      expect(visitIn(3).needsReferralReminder, isTrue);
      expect(visitIn(3, referralReady: true).needsReferralReminder, isFalse);
      expect(visitIn(-1).needsReferralReminder, isFalse); // sudah lewat
    });

    test('jadwal yang sudah selesai pindah ke riwayat', () async {
      final service = ControlService();
      await service.init();
      final next = service.nextOf(DemoIds.siti)!;
      expect(service.upcomingOf(DemoIds.siti), hasLength(1));

      await service.markDone(next);
      expect(service.nextOf(DemoIds.siti), isNull);
      expect(service.historyOf(DemoIds.siti).first.id, next.id);
    });
  });

  group('Catatan kesehatan (D7)', () {
    test('penilaian tensi dan gula darah', () {
      expect(bloodPressureLevel(120, 80), RecordLevel.normal);
      expect(bloodPressureLevel(140, 85), RecordLevel.tinggi);
      expect(bloodPressureLevel(130, 90), RecordLevel.tinggi);
      expect(bloodPressureLevel(85, 55), RecordLevel.rendah);

      HealthRecord sugar(int value) => HealthRecord(
          id: 'g', patientId: 'p', type: RecordType.gulaDarah, time: DateTime.now(), sugar: value);
      expect(sugar(65).level, RecordLevel.rendah);
      expect(sugar(150).level, isNull); // tergantung puasa/tidak, jadi tidak dinilai
      expect(sugar(210).level, RecordLevel.tinggi);
    });

    test('catatan baru jadi yang terbaru, dan bisa dihapus', () async {
      final service = HealthRecordService();
      await service.init();
      final record = HealthRecord(
        id: 'baru',
        patientId: DemoIds.siti,
        type: RecordType.tensi,
        time: DateTime.now().add(const Duration(minutes: 1)),
        systolic: 118,
        diastolic: 78,
      );

      await service.save(record);
      expect(service.latestOf(DemoIds.siti, RecordType.tensi)!.valueText, '118/78');

      await service.delete(record);
      expect(service.latestOf(DemoIds.siti, RecordType.tensi)!.id, isNot('baru'));
    });
  });
}
