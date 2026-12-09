import 'package:rawat_bareng/data/demo_ids.dart';
import 'package:rawat_bareng/models/medication_schedule.dart';
import 'package:rawat_bareng/services/medication_schedule_source.dart';
import 'package:rawat_bareng/services/reminder_notification_gateway.dart';

/// Sumber jadwal palsu untuk unit test D3/D5.
class InMemoryMedicationScheduleSource implements MedicationScheduleSource {
  InMemoryMedicationScheduleSource([List<MedicationSchedule>? schedules])
    : _schedules = List.of(schedules ?? const []);

  List<MedicationSchedule> _schedules;

  @override
  List<MedicationSchedule> get allSchedules => List.unmodifiable(_schedules);

  @override
  List<MedicationSchedule> schedulesFor(String patientId) => _schedules
      .where((schedule) => schedule.patientId == patientId)
      .toList(growable: false);

  void replaceAll(List<MedicationSchedule> schedules) {
    _schedules = List.of(schedules);
  }
}

/// Satu notifikasi yang "dijadwalkan" oleh gateway palsu.
class FakeScheduledNotification {
  const FakeScheduledNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final String? payload;
}

/// Gateway palsu: tidak memanggil plugin Android/iOS sama sekali.
class FakeNotificationGateway implements ReminderNotificationGateway {
  FakeNotificationGateway({
    this.supported = true,
    this.permissionResult = true,
  });

  final bool supported;

  final bool permissionResult;
  final Map<int, FakeScheduledNotification> scheduled = {};
  final List<int> cancelledIds = [];
  bool initialized = false;
  bool permissionRequested = false;
  bool failScheduling = false;

  @override
  bool get isSupported => supported;

  @override
  Future<bool> initialize() async {
    initialized = true;
    return supported;
  }

  @override
  Future<bool> requestPermissions() async {
    permissionRequested = true;
    return permissionResult;
  }

  @override
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    if (!supported || failScheduling) return false;
    scheduled[id] = FakeScheduledNotification(
      id: id,
      title: title,
      body: body,
      scheduledAt: scheduledAt,
      payload: payload,
    );
    return true;
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }
}

/// Membuat jadwal uji dengan nilai awal yang masuk akal.
MedicationSchedule testSchedule({
  String id = 'sch-test',
  String patientId = DemoIds.siti,
  String medicineId = 'med-amlodipin',
  String medicineName = 'Amlodipin',
  String strength = '5 mg',
  int doseAmount = 1,
  String doseUnit = 'tablet',
  List<MedicationTime> times = const [MedicationTime(7, 0)],
  required DateTime startDate,
  required DateTime endDate,
  String instruction = 'Sesudah makan',
}) => MedicationSchedule(
  id: id,
  patientId: patientId,
  medicineId: medicineId,
  medicineName: medicineName,
  strength: strength,
  doseAmount: doseAmount,
  doseUnit: doseUnit,
  times: times,
  startDate: startDate,
  endDate: endDate,
  instruction: instruction,
);
