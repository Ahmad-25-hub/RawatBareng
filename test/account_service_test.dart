import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/family_link.dart';
import 'package:rawat_bareng/services/account_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('keluarga baru bisa melihat pasien setelah pasien menyetujui', () async {
    final service = AccountService();
    await service.init();

    // Pasien mendaftar dan otomatis mendapat kode undangan
    await service.register(name: 'Ibu Ani', email: 'ani@test.com', password: 'rahasia', role: Role.pasien);
    final code = service.currentUser!.inviteCode!;
    expect(code.length, 6);

    // Keluarga mendaftar lalu memasukkan kode (huruf kecil tetap diterima)
    await service.logout();
    await service.register(name: 'Bayu', email: 'bayu@test.com', password: 'rahasia', role: Role.keluarga);
    expect(await service.requestLink('ZZZZZZ'), isNotNull);
    expect(await service.requestLink(code.toLowerCase()), isNull);
    expect(service.linkedUsers(LinkStatus.menunggu).single.name, 'Ibu Ani');
    expect(service.linkedUsers(LinkStatus.disetujui), isEmpty);

    // Pasien menyetujui
    await service.logout();
    await service.login('ani@test.com', 'rahasia');
    await service.approve(service.linkedUsers(LinkStatus.menunggu).single);

    // Sekarang keluarga bisa melihat pasien
    await service.logout();
    await service.login('bayu@test.com', 'rahasia');
    expect(service.linkedUsers(LinkStatus.disetujui).single.name, 'Ibu Ani');
  });

  test('email yang sudah terdaftar ditolak', () async {
    final service = AccountService();
    await service.init();
    final error = await service.register(
      name: 'Siti',
      email: 'pasien@demo.com',
      password: 'rahasia',
      role: Role.pasien,
    );
    expect(error, isNotNull);
  });
}
