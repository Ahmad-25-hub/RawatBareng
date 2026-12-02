import 'package:flutter/material.dart';

import '../../widgets/common.dart';
import '../profile_page.dart';
import 'family_home_page.dart';
import 'family_patients_page.dart';

/// Kerangka mode Keluarga: tiga tab dengan navigasi bawah.
class FamilyShell extends StatefulWidget {
  const FamilyShell({super.key});

  @override
  State<FamilyShell> createState() => _FamilyShellState();
}

class _FamilyShellState extends State<FamilyShell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: tab,
        children: const [
          FamilyHomePage(),
          FamilyPatientsPage(),
          ProfilePage(),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        index: tab,
        onTap: (i) => setState(() => tab = i),
        items: const [
          (Icons.home_rounded, 'Beranda'),
          (Icons.people_alt_rounded, 'Pasien'),
          (Icons.person_rounded, 'Profil'),
        ],
      ),
    );
  }
}
