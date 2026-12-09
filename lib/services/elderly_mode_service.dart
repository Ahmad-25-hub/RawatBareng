import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan pilihan Mode lansia (fitur D8) untuk setiap pasien.
///
/// Mode lansia: huruf lebih besar, beranda dengan sedikit tombol dan kontras
/// tinggi, dan pengingat bisa dibacakan.
class ElderlyModeService extends ChangeNotifier {
  static const storageKey = 'elderly_mode_users';

  /// Seberapa besar huruf di seluruh aplikasi saat mode lansia aktif.
  static const textScale = 1.2;

  late SharedPreferences _prefs;
  final _userIds = <String>{};

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString(storageKey);
    if (saved == null) return;
    try {
      _userIds.addAll((jsonDecode(saved) as List<dynamic>).cast<String>());
    } catch (error) {
      debugPrint('Pengaturan mode lansia tidak terbaca: $error');
    }
  }

  bool isOn(String userId) => _userIds.contains(userId);

  Future<void> setOn(String userId, bool on) async {
    if (on) {
      _userIds.add(userId);
    } else {
      _userIds.remove(userId);
    }
    await _prefs.setString(storageKey, jsonEncode(_userIds.toList()));
    notifyListeners();
  }
}

final elderlyMode = ElderlyModeService();
