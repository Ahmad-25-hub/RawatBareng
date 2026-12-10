import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/clinic_link.dart';
import 'package:rawat_bareng/models/family_link.dart';
import 'package:rawat_bareng/screens/patient/patient_clinic_page.dart';
import 'package:rawat_bareng/services/account_service.dart';
import 'package:rawat_bareng/services/clinic_link_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Server palsu: tautan klinik disimpan di memori dan bisa dibuat offline.
class FakeClinicLinkRemote implements ClinicLinkRemote {
  final links = <String, List<ClinicLink>>{};
  final calls = <String>[];
  bool offline = false;
  void Function()? onChange;
  int watching = 0;

  void _check() {
    if (offline) throw Exception('tidak ada internet');
  }

  ClinicLink request(String patientId, String clinicId, String name) {
    final link = ClinicLink(
      clinicId: clinicId,
      clinicName: name,
      clinicAddress: 'Jl. Merdeka 1',
      status: LinkStatus.menunggu,
      requestedAt: DateTime(2026, 12, 9, 8),
    );
    links.putIfAbsent(patientId, () => []).add(link);
    return link;
  }

  @override
  Future<List<ClinicLink>> fetchMine(String patientId) async {
    _check();
    return [...?links[patientId]];
  }

  @override
  Future<void> approve(String clinicId) async {
    _check();
    calls.add('approve $clinicId');
    for (final list in links.values) {
      final i = list.indexWhere((link) => link.clinicId == clinicId);
      if (i < 0) continue;
      final old = list[i];
      list[i] = ClinicLink(
        clinicId: old.clinicId,
        clinicName: old.clinicName,
        clinicAddress: old.clinicAddress,
        status: LinkStatus.disetujui,
        requestedAt: old.requestedAt,
        approvedAt: DateTime(2026, 12, 10, 9),
      );
      return;
    }
    // Sama dengan RPC approve_clinic_link saat permintaannya sudah dibatalkan.
    throw const PostgrestException(message: 'Permintaan klinik tidak ditemukan', code: 'P0001');
  }

  @override
  Future<void> remove(String clinicId, String patientId) async {
    _check();
    calls.add('remove $clinicId');
    links[patientId]?.removeWhere((link) => link.clinicId == clinicId);
  }

  @override
  Future<void> Function() watch(String patientId, void Function() onChange) {
    watching++;
    this.onChange = onChange;
    return () async => watching--;
  }
}

void main() {
  late FakeClinicLinkRemote remote;
  late ClinicLinkService service;

  setUp(() {
    remote = FakeClinicLinkRemote();
    service = ClinicLinkService(remote);
  });

  group('ClinicLink.fromRow', () {
    test('membaca baris clinic_patients beserta nama klinik', () {
      final link = ClinicLink.fromRow({
        'clinic_id': 'k1',
        'status': 'disetujui',
        'created_at': '2026-12-01T01:00:00Z',
        'approved_at': '2026-12-02T01:00:00Z',
        'clinics': {'name': 'Klinik Sehat Bersama', 'address': 'Jl. Melati 5'},
      });
      expect(link.clinicName, 'Klinik Sehat Bersama');
      expect(link.clinicAddress, 'Jl. Melati 5');
      expect(link.isApproved, isTrue);
      expect(link.approvedAt, isNotNull);
    });

    test('permintaan yang menunggu belum punya waktu persetujuan', () {
      final link = ClinicLink.fromRow({
        'clinic_id': 'k1',
        'status': 'menunggu',
        'created_at': '2026-12-01T01:00:00Z',
        'approved_at': null,
        'clinics': null,
      });
      expect(link.isApproved, isFalse);
      expect(link.approvedAt, isNull);
      expect(link.clinicName, 'Klinik');
    });
  });

  group('ClinicLinkService (Klinik saya)', () {
    test('memisahkan permintaan baru dan klinik yang sudah disetujui', () async {
      remote.request('pasien', 'k1', 'Klinik Sehat');
      remote.request('pasien', 'k2', 'RSUD Kota');
      remote.request('orang-lain', 'k3', 'Klinik Lain');
      await remote.approve('k2');

      await service.useAccount('pasien');
      expect(service.loaded, isTrue);
      expect(service.waiting.map((link) => link.clinicName), ['Klinik Sehat']);
      expect(service.linked.map((link) => link.clinicName), ['RSUD Kota']);
    });

    test('menyetujui memindahkan klinik ke daftar terhubung', () async {
      final link = remote.request('pasien', 'k1', 'Klinik Sehat');
      await service.useAccount('pasien');

      expect(await service.approve(link), isNull);
      expect(remote.calls, ['approve k1']);
      expect(service.waiting, isEmpty);
      expect(service.linked.single.clinicId, 'k1');
    });

    test('menolak atau mencabut akses menghapus tautan', () async {
      final link = remote.request('pasien', 'k1', 'Klinik Sehat');
      await service.useAccount('pasien');

      expect(await service.remove(link), isNull);
      expect(remote.calls, ['remove k1']);
      expect(service.waiting, isEmpty);
      expect(service.linked, isEmpty);
    });

    test('pesan dari database ditampilkan apa adanya', () async {
      final link = remote.request('pasien', 'k1', 'Klinik Sehat');
      await service.useAccount('pasien');
      remote.links['pasien']!.clear(); // klinik membatalkan permintaannya

      expect(await service.approve(link), 'Permintaan klinik tidak ditemukan');
    });

    test('tanpa internet: daftar terakhir tetap ada dan ada pesan', () async {
      final link = remote.request('pasien', 'k1', 'Klinik Sehat');
      await service.useAccount('pasien');

      remote.offline = true;
      expect(await service.approve(link), AccountService.offlineMessage);
      await service.refresh();
      expect(service.loadError, AccountService.offlineMessage);
      expect(service.waiting, hasLength(1));

      remote.offline = false;
      await service.refresh();
      expect(service.loadError, isNull);
    });

    test('perubahan dari server (Realtime) memuat ulang daftar', () async {
      await service.useAccount('pasien');
      expect(service.waiting, isEmpty);

      remote.request('pasien', 'k1', 'Klinik Sehat');
      remote.onChange!();
      await Future<void>.delayed(Duration.zero);
      expect(service.waiting, hasLength(1));
    });

    test('ganti akun: data lama dibuang, keluarga tidak memantau', () async {
      remote.request('pasien', 'k1', 'Klinik Sehat');
      await service.useAccount('pasien');
      expect(remote.watching, 1);

      await service.useAccount(null);
      expect(remote.watching, 0);
      expect(service.loaded, isFalse);
      expect(service.waiting, isEmpty);
    });
  });

  testWidgets('halaman Klinik saya: setujui permintaan klinik', (tester) async {
    remote.request('pasien', 'k1', 'Klinik Sehat Bersama');
    await service.useAccount('pasien');

    await tester.pumpWidget(MaterialApp(home: PatientClinicPage(service: service)));
    expect(find.text('Permintaan dari klinik'), findsOneWidget);
    expect(find.text('Klinik Sehat Bersama'), findsOneWidget);

    await tester.tap(find.text('Setujui'));
    await tester.pumpAndSettle();

    expect(find.text('Permintaan dari klinik'), findsNothing);
    expect(find.text('Bisa melihat datamu'), findsOneWidget);
    expect(find.text('Klinik Sehat Bersama sekarang bisa melihat datamu.'), findsOneWidget);
  });
}
