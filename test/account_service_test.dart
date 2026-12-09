import 'package:flutter_test/flutter_test.dart';
import 'package:rawat_bareng/models/app_user.dart';
import 'package:rawat_bareng/models/family_link.dart';
import 'package:rawat_bareng/services/account_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Aturan penautan (kode undangan, persetujuan, siapa boleh melihat apa) ada
// di database dan diuji lewat SQL. Di sini hanya bagian yang ada di Dart.
void main() {
  test('profil dari Supabase terbaca, termasuk akun klinik', () {
    final user = AppUser.fromRow({
      'id': '00000000-0000-4000-8000-000000000001',
      'name': 'Ibu Siti Aminah',
      'email': 'pasien@demo.com',
      'role': 'pasien',
      'invite_code': 'SITI24',
      'created_at': '2026-12-09T00:00:00Z',
    });
    expect(user.role, Role.pasien);
    expect(user.inviteCode, 'SITI24');
    expect(user.shortName, 'Ibu Siti');
    expect(AppUser.fromJson(user.toJson()).name, 'Ibu Siti Aminah');

    expect(AppUser.fromRow({'id': 'x', 'name': 'Petugas', 'email': 'k@x', 'role': 'klinik'}).role, Role.klinik);
  });

  test('tautan keluarga dari Supabase terbaca', () {
    final link = FamilyLink.fromRow({'patient_id': 'p', 'family_id': 'f', 'status': 'disetujui'});
    expect(link.status, LinkStatus.disetujui);
    expect(link.otherSide('f'), 'p');
    expect(FamilyLink.fromRow(link.toJson()).familyId, 'f');
  });

  test('kesalahan Supabase Auth diterjemahkan', () {
    expect(
      AccountService.authMessage(const AuthException('Invalid login credentials', code: 'invalid_credentials')),
      'Email atau kata sandi salah',
    );
    expect(
      AccountService.authMessage(const AuthException('User already registered', code: 'user_already_exists')),
      'Email ini sudah terdaftar',
    );
    expect(AccountService.authMessage(AuthRetryableFetchException()), AccountService.offlineMessage);
  });
}
