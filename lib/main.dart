import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/app_user.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/family/family_shell.dart';
import 'screens/patient/patient_shell.dart';
import 'services/account_service.dart';
import 'services/control_service.dart';
import 'services/health_record_service.dart';
import 'services/medication_reminder_service.dart';
import 'services/medication_schedule_source.dart';
import 'services/medicine_stock_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await accounts.init();
  await controls.init();
  await healthRecords.init();

  // D3 membaca jadwal D2 lebih dulu, lalu D5 memakai jadwal yang sama untuk
  // menghitung perkiraan stok habis. Pengingat disusun ulang setiap aplikasi
  // dibuka agar jadwal baru/berubah langsung terpasang.
  await medicationSchedules.init();
  await medicineStocks.init();
  await medicationReminders.init();

  runApp(const RawatBarengApp());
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
