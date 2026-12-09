import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/demo_ids.dart';
import '../models/app_user.dart';
import '../models/family_link.dart';

/// Mengurus akun dan penautan keluarga (fitur D1) memakai Supabase:
/// Supabase Auth untuk masuk/daftar, tabel `profiles` dan `family_links`
/// untuk data, dan RPC di `supabase/migrations` untuk menautkan akun.
///
/// Profil dan tautan terakhir juga disimpan di HP, supaya aplikasi tetap bisa
/// dibuka (dan pengingat obat tetap jalan) saat tidak ada internet.
class AccountService extends ChangeNotifier {
  /// [_client] hanya diisi saat tes; biasanya null (memakai Supabase utama).
  AccountService([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const _cacheKey = 'account_cache_v2';
  static const _timeout = Duration(seconds: 10);
  static const offlineMessage = 'Tidak bisa terhubung ke server. Periksa koneksi internet.';
  static const clinicMessage = 'Akun klinik dipakai di dashboard web, bukan di aplikasi HP.';

  late SharedPreferences _prefs;
  final _people = <String, AppUser>{};
  List<FamilyLink> _links = [];
  RealtimeChannel? _channel;

  /// Pengguna yang sedang masuk. null berarti belum masuk.
  AppUser? currentUser;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final session = _db.auth.currentSession;
    if (session == null) return;

    // Tampilkan data terakhir dulu, lalu perbarui dari server. Jika belum
    // ada cadangan (baru pasang ulang), tunggu data dari server.
    _readCache(session.user.id);
    if (currentUser != null) {
      unawaited(_load(session.user.id));
    } else {
      await _load(session.user.id);
    }
  }

  // ---------------- Akun ----------------

  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required Role role,
  }) async {
    name = name.trim();
    email = email.trim().toLowerCase();
    if (name.isEmpty) return 'Nama wajib diisi';
    if (!email.contains('@')) return 'Format email belum benar';
    if (password.length < 6) return 'Kata sandi minimal 6 karakter';

    try {
      // Profil dibuat otomatis oleh trigger `handle_new_user` di database.
      final result = await _db.auth
          .signUp(email: email, password: password, data: {'name': name, 'role': role.name})
          .timeout(_timeout);
      final user = result.user;
      if (user == null || result.session == null) {
        return 'Akun dibuat. Buka email kamu untuk konfirmasi, lalu masuk.';
      }
      return await _afterSignIn(user.id);
    } on AuthException catch (error) {
      return authMessage(error);
    } catch (error) {
      debugPrint('Gagal mendaftar: $error');
      return offlineMessage;
    }
  }

  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> login(String email, String password) async {
    try {
      final result = await _db.auth
          .signInWithPassword(email: email.trim().toLowerCase(), password: password)
          .timeout(_timeout);
      return await _afterSignIn(result.user!.id);
    } on AuthException catch (error) {
      return authMessage(error);
    } catch (error) {
      debugPrint('Gagal masuk: $error');
      return offlineMessage;
    }
  }

  /// Akun demo dibuat oleh `supabase/seed_demo.sql`.
  Future<String?> loginDemo(Role role) {
    final email = role == Role.pasien ? 'pasien@demo.com' : 'keluarga@demo.com';
    return login(email, DemoIds.password);
  }

  Future<void> logout() async {
    await _stopListening();
    currentUser = null;
    _links = [];
    _people.clear();
    await _prefs.remove(_cacheKey);
    notifyListeners();
    try {
      await _db.auth.signOut();
    } catch (error) {
      debugPrint('Gagal keluar di server: $error');
    }
  }

  // ---------------- Penautan keluarga ----------------

  /// Orang yang tertaut dengan pengguna yang sedang masuk.
  /// Untuk pasien isinya keluarga, untuk keluarga isinya pasien.
  List<AppUser> linkedUsers(LinkStatus status) {
    final myId = currentUser!.id;
    return [
      for (final link in _links)
        if (link.status == status && link.involves(myId)) ?_people[link.otherSide(myId)],
    ];
  }

  /// Keluarga memasukkan kode undangan dari pasien.
  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> requestLink(String code) =>
      _call(() => _db.rpc('request_family_link', params: {'p_code': code}));

  /// Pasien menyetujui permintaan dari keluarga.
  Future<String?> approve(AppUser family) =>
      _call(() => _db.rpc('approve_family_link', params: {'p_family': family.id}));

  /// Menolak permintaan, membatalkan permintaan, atau mencabut akses.
  Future<String?> removeLink(AppUser other) async {
    final link = _linkWith(other.id);
    if (link == null) return null;
    return _call(() => _db
        .from('family_links')
        .delete()
        .match({'patient_id': link.patientId, 'family_id': link.familyId}));
  }

  /// Pasien membuat kode undangan baru. Kode lama tidak berlaku lagi.
  Future<String?> renewInviteCode() => _call(() => _db.rpc('renew_invite_code'));

  /// Memuat ulang profil dan tautan dari server.
  Future<void> refresh() async {
    final id = currentUser?.id;
    if (id != null) await _load(id);
  }

  // ---------------- Bantuan internal ----------------

  /// Menjalankan satu perintah ke server lalu memuat ulang data.
  /// Pesan dari database (RPC) sudah berbahasa Indonesia.
  Future<String?> _call(Future<Object?> Function() action) async {
    try {
      await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      return error.message;
    } catch (error) {
      debugPrint('Perintah ke server gagal: $error');
      return offlineMessage;
    }
    await refresh();
    return null;
  }

  Future<String?> _afterSignIn(String userId) async {
    final error = await _load(userId);
    if (error == null) return null;
    try {
      await _db.auth.signOut();
    } catch (_) {}
    return error;
  }

  /// Mengambil profil sendiri, tautan, dan profil orang yang tertaut.
  /// Mengembalikan pesan kesalahan, atau null jika berhasil. Jika gagal, data
  /// yang sedang tampil tidak diubah.
  Future<String?> _load(String userId) async {
    try {
      final me = AppUser.fromRow(
        await _db.from('profiles').select().eq('id', userId).single().timeout(_timeout),
      );
      if (me.role == Role.klinik) return clinicMessage;

      final links = [
        for (final row in await _db.from('family_links').select().timeout(_timeout))
          FamilyLink.fromRow(row),
      ];
      final otherIds = {for (final link in links) link.otherSide(userId)}.toList();
      final others = otherIds.isEmpty
          ? const <Map<String, dynamic>>[]
          : await _db.from('profiles').select().inFilter('id', otherIds).timeout(_timeout);

      currentUser = me;
      _links = links;
      _people
        ..clear()
        ..addAll({for (final row in others) row['id'] as String: AppUser.fromRow(row)});
      await _writeCache();
      _listen(userId);
      notifyListeners();
      return null;
    } catch (error) {
      debugPrint('Gagal memuat akun: $error');
      return 'Gagal memuat profil. $offlineMessage';
    }
  }

  /// Permintaan keluarga baru, persetujuan, atau pencabutan langsung terlihat
  /// tanpa perlu membuka ulang aplikasi.
  void _listen(String userId) {
    if (_channel != null) return;
    _channel = _db
        .channel('akun-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'family_links',
          callback: (_) => unawaited(refresh()),
        )
        .subscribe();
  }

  Future<void> _stopListening() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await _db.removeChannel(channel);
  }

  FamilyLink? _linkWith(String otherId) {
    final myId = currentUser!.id;
    return _links.where((l) => l.involves(myId) && l.involves(otherId)).firstOrNull;
  }

  void _readCache(String userId) {
    final saved = _prefs.getString(_cacheKey);
    if (saved == null) return;
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      final user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
      if (user.id != userId) return;
      currentUser = user;
      _links = [for (final row in json['links'] as List) FamilyLink.fromRow(row as Map<String, dynamic>)];
      _people
        ..clear()
        ..addAll({
          for (final row in json['people'] as List)
            row['id'] as String: AppUser.fromJson(row as Map<String, dynamic>),
        });
    } catch (error) {
      debugPrint('Cadangan akun tidak terbaca: $error');
    }
  }

  Future<void> _writeCache() => _prefs.setString(
        _cacheKey,
        jsonEncode({
          'user': currentUser!.toJson(),
          'links': [for (final link in _links) link.toJson()],
          'people': [for (final person in _people.values) person.toJson()],
        }),
      );

  /// Menerjemahkan kesalahan Supabase Auth ke pesan untuk pengguna.
  @visibleForTesting
  static String authMessage(AuthException error) => switch (error.code) {
        'invalid_credentials' => 'Email atau kata sandi salah',
        'user_already_exists' || 'email_exists' => 'Email ini sudah terdaftar',
        'weak_password' => 'Kata sandi terlalu lemah. Minimal 6 karakter.',
        'email_address_invalid' => 'Format email belum benar',
        'email_not_confirmed' => 'Email belum dikonfirmasi. Cek kotak masuk email kamu.',
        'over_request_rate_limit' || 'over_email_send_rate_limit' =>
          'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
        'signup_disabled' => 'Pendaftaran akun baru sedang ditutup.',
        _ when error is AuthRetryableFetchException => offlineMessage,
        _ => 'Gagal: ${error.message}',
      };
}

/// Satu objek yang dipakai bersama oleh semua layar.
final accounts = AccountService();
