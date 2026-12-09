import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/account_service.dart';
import '../services/elderly_mode_service.dart';
import '../services/voice_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Tab "Profil", dipakai oleh pasien dan keluarga.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> logout(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Kamu bisa masuk lagi kapan saja.',
      confirmLabel: 'Keluar',
    );
    if (ok) await accounts.logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = accounts.currentUser!;
    final isPatient = user.role == Role.pasien;

    return PageBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 120),
          children: [
            Center(child: Avatar(name: user.name, size: 96)),
            const SizedBox(height: 16),
            Text(
              user.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(user.email, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSoft)),
            const SizedBox(height: 12),
            Center(
              child: StatusChip(
                isPatient ? 'Pasien' : 'Keluarga',
                color: AppColors.primary,
                icon: isPatient ? Icons.favorite_rounded : Icons.family_restroom_rounded,
              ),
            ),
            const SizedBox(height: 28),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  const _MenuRow(Icons.notifications_active_rounded, 'Pengaturan notifikasi', AppColors.blue),
                  if (isPatient) _ElderlyModeRow(userId: user.id),
                  const _MenuRow(Icons.shield_rounded, 'Privasi & data', AppColors.green),
                  const _MenuRow(Icons.help_rounded, 'Bantuan', AppColors.pink),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const InfoNote(
              icon: Icons.info_outline_rounded,
              text: 'RawatBareng adalah alat bantu pengingat, bukan pengganti '
                  'nasihat dokter atau apoteker.',
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => logout(context),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Keluar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => showSoon(context, label),
      leading: SoftIcon(icon, color: color, size: 40),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSoft),
    );
  }
}

/// Sakelar Mode lansia (D8): huruf besar, beranda sederhana, pengingat dibacakan.
class _ElderlyModeRow extends StatelessWidget {
  const _ElderlyModeRow({required this.userId});

  final String userId;

  Future<void> toggle(BuildContext context, bool on) async {
    await elderlyMode.setOn(userId, on);
    if (on) {
      await voice.speak('Mode lansia aktif. Huruf diperbesar dan pengingat bisa dibacakan.');
    }
    if (context.mounted) {
      showMessage(context, on ? 'Mode lansia aktif' : 'Mode lansia dimatikan');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: elderlyMode,
      builder: (context, _) {
        final on = elderlyMode.isOn(userId);
        return SwitchListTile(
          value: on,
          onChanged: (value) => toggle(context, value),
          secondary: const SoftIcon(Icons.text_increase_rounded, color: AppColors.orange, size: 40),
          title: const Text('Mode lansia', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text(
            'Huruf besar, tombol lebih sedikit, pengingat dibacakan',
            style: TextStyle(color: AppColors.textSoft, fontSize: 12.5),
          ),
        );
      },
    );
  }
}
