import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/family_link.dart';

/// Mengurus akun dan penautan keluarga (fitur D1).
///
/// Untuk sementara semua data disimpan di HP memakai shared_preferences,
/// supaya aplikasi bisa dicoba tanpa server. Nanti isi kelas ini diganti
/// dengan Supabase Auth + Database, sedangkan layar-layarnya tetap sama.
class AccountService extends ChangeNotifier {
  late SharedPreferences _prefs;
  List<AppUser> _users = [];
  List<FamilyLink> _links = [];

  /// Pengguna yang sedang masuk. null berarti belum masuk.
  AppUser? currentUser;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final savedUsers = _prefs.getString('users');
    if (savedUsers == null) {
      _addDemoData();
      await _save();
    } else {
      _users = [for (final json in jsonDecode(savedUsers)) AppUser.fromJson(json)];
      _links = [
        for (final json in jsonDecode(_prefs.getString('links') ?? '[]')) FamilyLink.fromJson(json),
      ];
    }
    currentUser = _userById(_prefs.getString('session'));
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
    if (_users.any((u) => u.email == email)) return 'Email ini sudah terdaftar';

    final user = AppUser(
      id: 'u${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      email: email,
      password: password,
      role: role,
      inviteCode: role == Role.pasien ? _generateCode() : null,
    );
    _users.add(user);
    await _startSession(user);
    return null;
  }

  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> login(String email, String password) async {
    final user = _users.where((u) => u.email == email.trim().toLowerCase()).firstOrNull;
    if (user == null || user.password != password) return 'Email atau kata sandi salah';
    await _startSession(user);
    return null;
  }

  Future<String?> loginDemo(Role role) {
    final email = role == Role.pasien ? 'pasien@demo.com' : 'keluarga@demo.com';
    return login(email, _demoPassword);
  }

  Future<void> logout() async {
    currentUser = null;
    await _prefs.remove('session');
    notifyListeners();
  }

  // ---------------- Penautan keluarga ----------------

  /// Orang yang tertaut dengan pengguna yang sedang masuk.
  /// Untuk pasien isinya keluarga, untuk keluarga isinya pasien.
  List<AppUser> linkedUsers(LinkStatus status) {
    final myId = currentUser!.id;
    final otherIds = {
      for (final link in _links)
        if (link.status == status && link.involves(myId)) link.otherSide(myId),
    };
    return _users.where((u) => otherIds.contains(u.id)).toList();
  }

  /// Keluarga memasukkan kode undangan dari pasien.
  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> requestLink(String code) async {
    final patient = _users
        .where((u) => u.role == Role.pasien && u.inviteCode == code.trim().toUpperCase())
        .firstOrNull;
    if (patient == null) return 'Kode tidak ditemukan. Coba periksa lagi.';
    if (_linkWith(patient.id) != null) {
      return 'Kamu sudah mengirim permintaan ke ${patient.name}.';
    }
    _links.add(FamilyLink(patientId: patient.id, familyId: currentUser!.id));
    await _saveAndNotify();
    return null;
  }

  /// Pasien menyetujui permintaan dari keluarga.
  Future<void> approve(AppUser family) async {
    _linkWith(family.id)?.status = LinkStatus.disetujui;
    await _saveAndNotify();
  }

  /// Menolak permintaan, membatalkan permintaan, atau mencabut akses.
  Future<void> removeLink(AppUser other) async {
    _links.remove(_linkWith(other.id));
    await _saveAndNotify();
  }

  /// Pasien membuat kode undangan baru. Kode lama tidak berlaku lagi.
  Future<void> renewInviteCode() async {
    currentUser!.inviteCode = _generateCode();
    await _saveAndNotify();
  }

  // ---------------- Bantuan internal ----------------

  FamilyLink? _linkWith(String otherId) {
    final myId = currentUser!.id;
    return _links.where((l) => l.involves(myId) && l.involves(otherId)).firstOrNull;
  }

  AppUser? _userById(String? id) => _users.where((u) => u.id == id).firstOrNull;

  /// Kode 6 karakter tanpa huruf O/I dan angka 0/1 agar tidak tertukar.
  String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    while (true) {
      final code = List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
      if (!_users.any((u) => u.inviteCode == code)) return code;
    }
  }

  Future<void> _startSession(AppUser user) async {
    currentUser = user;
    await _prefs.setString('session', user.id);
    await _saveAndNotify();
  }

  Future<void> _save() async {
    await _prefs.setString('users', jsonEncode([for (final u in _users) u.toJson()]));
    await _prefs.setString('links', jsonEncode([for (final l in _links) l.toJson()]));
  }

  Future<void> _saveAndNotify() async {
    await _save();
    notifyListeners();
  }

  // ---------------- Akun demo ----------------

  static const _demoPassword = 'demo123';

  void _addDemoData() {
    _users = [
      AppUser(id: 'siti', name: 'Ibu Siti Aminah', email: 'pasien@demo.com',
          password: _demoPassword, role: Role.pasien, inviteCode: 'SITI24'),
      AppUser(id: 'budi', name: 'Pak Budi Santoso', email: 'budi@demo.com',
          password: _demoPassword, role: Role.pasien, inviteCode: 'BUDI24'),
      AppUser(id: 'rina', name: 'Rina Wulandari', email: 'keluarga@demo.com',
          password: _demoPassword, role: Role.keluarga),
      AppUser(id: 'dimas', name: 'Dimas Pratama', email: 'dimas@demo.com',
          password: _demoPassword, role: Role.keluarga),
    ];
    _links = [
      FamilyLink(patientId: 'siti', familyId: 'rina', status: LinkStatus.disetujui),
      FamilyLink(patientId: 'budi', familyId: 'rina', status: LinkStatus.disetujui),
      FamilyLink(patientId: 'siti', familyId: 'dimas'), // masih menunggu persetujuan
    ];
  }
}

/// Satu objek yang dipakai bersama oleh semua layar.
final accounts = AccountService();
