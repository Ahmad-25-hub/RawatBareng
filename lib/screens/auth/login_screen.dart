import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  String? error;
  bool loading = false;

  /// Menjalankan proses masuk. Jika berhasil, kembali ke layar utama
  /// (main.dart otomatis menampilkan dashboard sesuai peran).
  Future<void> run(Future<String?> Function() action) async {
    setState(() {
      loading = true;
      error = null;
    });
    final result = await action();
    if (!mounted) return;
    if (result == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() {
        loading = false;
        error = result;
      });
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(),
      body: PageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Selamat datang\nkembali 👋',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.2),
              ),
              const SizedBox(height: 8),
              const Text(
                'Masuk untuk melanjutkan.',
                style: TextStyle(fontSize: 15.5, color: AppColors.textSoft),
              ),
              const SizedBox(height: 32),
              const FieldLabel('Email'),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  hintText: 'nama@email.com',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 16),
              const FieldLabel('Kata sandi'),
              PasswordField(controller: passwordController),
              if (error != null) ErrorBox(error!),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: loading
                    ? null
                    : () => run(() => accounts.login(emailController.text, passwordController.text)),
                child: const Text('Masuk'),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Belum punya akun?', style: TextStyle(color: AppColors.textSoft)),
                  TextButton(
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterScreen()),
                    ),
                    child: const Text('Daftar', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Row(
                children: [
                  Expanded(child: Divider(color: AppColors.border)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('atau coba akun demo', style: TextStyle(color: AppColors.textSoft, fontSize: 13)),
                  ),
                  Expanded(child: Divider(color: AppColors.border)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DemoButton(
                      icon: Icons.favorite_rounded,
                      color: AppColors.pink,
                      title: 'Pasien',
                      subtitle: 'Ibu Siti',
                      onTap: () => run(() => accounts.loginDemo(Role.pasien)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _DemoButton(
                      icon: Icons.family_restroom_rounded,
                      color: AppColors.primary,
                      title: 'Keluarga',
                      subtitle: 'Rina',
                      onTap: () => run(() => accounts.loginDemo(Role.keluarga)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DemoButton extends StatelessWidget {
  const _DemoButton({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          SoftIcon(icon, color: color, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
