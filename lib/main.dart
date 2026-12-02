import 'package:flutter/material.dart';

import 'models/app_user.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/family/family_shell.dart';
import 'screens/patient/patient_shell.dart';
import 'services/account_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await accounts.init();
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
      // Layar utama berganti otomatis saat pengguna masuk atau keluar.
      home: ListenableBuilder(
        listenable: accounts,
        builder: (context, _) {
          final user = accounts.currentUser;
          if (user == null) return const WelcomeScreen();
          if (user.role == Role.pasien) return PatientShell(key: ValueKey(user.id));
          return FamilyShell(key: ValueKey(user.id));
        },
      ),
    );
  }
}
