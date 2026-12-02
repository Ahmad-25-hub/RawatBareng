import 'package:flutter/material.dart';

import '../../widgets/common.dart';
import '../profile_page.dart';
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
          PatientHomePage(onOpenFamily: () => setState(() => tab = 1)),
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
