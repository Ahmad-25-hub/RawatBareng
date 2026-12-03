import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/app_user.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/family/family_shell.dart';
import 'screens/patient/patient_shell.dart';
import 'services/account_service.dart';
import 'services/control_service.dart';
import 'services/dose_log_service.dart';
import 'services/health_record_service.dart';
import 'services/medication_reminder_service.dart';
import 'services/medication_schedule_service.dart';
import 'services/medicine_stock_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await accounts.init();
  await controls.init();
  await healthRecords.init();

  // Jadwal obat (D2) dibaca lebih dulu. Stok (D5) memakainya untuk
  // menghitung perkiraan habis, dan pengingat (D3) disusun dari jadwal yang
  // sama setiap aplikasi dibuka.
  await medicationSchedules.init();
  await medicineStocks.init();
  await medicationReminders.init();
  // Catat minum (D4) disiapkan setelah D2, D3, dan D5 karena memakai ketiganya.
  await doseLogs.init();
  doseLogs.startAutoCheck();
  connectMedicationFeatures();
  // Saat aplikasi kembali dibuka, langsung periksa dosis yang terlewat.
  AppLifecycleListener(onResume: () => unawaited(doseLogs.sweep()));

  runApp(const RawatBarengApp());
}

/// Setiap jadwal obat (D2) ditambah, diubah, atau dihapus, perkiraan stok
/// (D5) dihitung ulang dan pengingat (D3) disusun ulang supaya jam yang baru
/// langsung terpasang dan jadwal yang dihapus tidak berbunyi lagi. Catat minum
/// (D4) mulai memantau jadwal baru sejak saat itu.
void connectMedicationFeatures() {
  medicationSchedules.addListener(() {
    medicineStocks.refresh();
    unawaited(medicationReminders.syncAll());
    unawaited(doseLogs.sweep());
  });
}

class RawatBarengApp extends StatelessWidget {
  const RawatBarengApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RawatBareng',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Kalender, jam, dan tombol bawaan memakai bahasa Indonesia.
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Layar utama berganti otomatis saat pengguna masuk atau keluar.
      home: ListenableBuilder(
        listenable: accounts,
        builder: (context, _) {
          final user = accounts.currentUser;
          if (user == null) return const WelcomeScreen();
          if (user.role == Role.pasien) {
            return PatientShell(key: ValueKey(user.id));
          }
          return FamilyShell(key: ValueKey(user.id));
        },
      ),
    );
  }
}
