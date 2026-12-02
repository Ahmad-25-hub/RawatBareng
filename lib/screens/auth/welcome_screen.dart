import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              children: [
                const BrandLogo(),
                const Expanded(
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: _HeroIllustration()),
                  ),
                ),
                const Text(
                  'Rawat orang tersayang,\nbersama-sama.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.25),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Pengingat obat dan jadwal kontrol untuk pasien, '
                  'dengan keluarga yang ikut memantau dari jauh.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, color: AppColors.textSoft, height: 1.5),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RegisterScreen()),
                  ),
                  child: const Text('Mulai sekarang'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  child: const Text('Saya sudah punya akun'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ilustrasi lingkaran dengan kartu-kartu kecil yang melayang.
class _HeroIllustration extends StatelessWidget {
  const _HeroIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 330,
      height: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          Container(
            width: 170,
            height: 170,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.primarySoft),
          ),
          Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.primaryGradient,
              boxShadow: [BoxShadow(color: Color(0x557C5CFC), blurRadius: 30, offset: Offset(0, 12))],
            ),
            child: const Icon(Icons.volunteer_activism_rounded, color: Colors.white, size: 52),
          ),
          const Positioned(
            top: 28,
            left: 0,
            child: _FloatingChip(
              icon: Icons.medication_rounded,
              color: AppColors.red,
              title: 'Amlodipin 5 mg',
              subtitle: '07.00 · Sudah diminum',
            ),
          ),
          const Positioned(
            top: 120,
            right: 0,
            child: _FloatingChip(
              icon: Icons.favorite_rounded,
              color: AppColors.pink,
              title: '120/80',
              subtitle: 'Tensi pagi ini',
            ),
          ),
          const Positioned(
            bottom: 22,
            left: 16,
            child: _FloatingChip(
              icon: Icons.notifications_active_rounded,
              color: AppColors.orange,
              title: 'Kabar untuk Rina',
              subtitle: 'Ibu sudah minum obat',
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingChip extends StatelessWidget {
  const _FloatingChip({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftIcon(icon, color: color, size: 36),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textSoft)),
            ],
          ),
        ],
      ),
    );
  }
}
