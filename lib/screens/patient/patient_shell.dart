import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../services/elderly_mode_service.dart';
import '../../widgets/common.dart';
import '../profile_page.dart';
import 'elderly_home_page.dart';
import 'patient_family_page.dart';
import 'patient_home_page.dart';

/// Kerangka mode Pasien: tiga tab dengan navigasi bawah.
class PatientShell extends StatefulWidget {
  const PatientShell({super.key});

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: tab,
        children: [
          // Mode lansia (D8) memakai beranda yang lebih sederhana.
          ListenableBuilder(
            listenable: elderlyMode,
            builder: (context, _) => elderlyMode.isOn(accounts.currentUser!.id)
                ? const ElderlyHomePage()
                : PatientHomePage(onOpenFamily: () => setState(() => tab = 1)),
          ),
          const PatientFamilyPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: tab,
        onTap: (i) => setState(() => tab = i),
        items: const [
          (Icons.home_rounded, 'Beranda'),
          (Icons.people_alt_rounded, 'Keluarga'),
          (Icons.person_rounded, 'Profil'),
        ],
      ),
    );
  }
}
