import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/account_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  Role role = Role.pasien;
  String? error;
  bool loading = false;

  Future<void> submit() async {
    setState(() {
      loading = true;
      error = null;
    });
    final result = await accounts.register(
      name: nameController.text,
      email: emailController.text,
      password: passwordController.text,
      role: role,
    );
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
    nameController.dispose();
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
                'Buat akun baru ✨',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Pilih dulu peranmu di RawatBareng.',
                style: TextStyle(fontSize: 15.5, color: AppColors.textSoft),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _RoleCard(
                      icon: Icons.favorite_rounded,
                      title: 'Pasien',
                      description: 'Saya yang minum obat',
                      selected: role == Role.pasien,
                      onTap: () => setState(() => role = Role.pasien),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RoleCard(
                      icon: Icons.family_restroom_rounded,
                      title: 'Keluarga',
                      description: 'Saya ingin memantau',
                      selected: role == Role.keluarga,
                      onTap: () => setState(() => role = Role.keluarga),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const FieldLabel('Nama lengkap'),
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Contoh: Siti Aminah',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 16),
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
              PasswordField(controller: passwordController, hint: 'Minimal 6 karakter'),
              if (error != null) ErrorBox(error!),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: loading ? null : submit,
                child: const Text('Buat akun'),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Sudah punya akun?', style: TextStyle(color: AppColors.textSoft)),
                  TextButton(
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    ),
                    child: const Text('Masuk', style: TextStyle(fontWeight: FontWeight.w700)),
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

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SoftIcon(icon, color: AppColors.primary, size: 44),
                const Spacer(),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? AppColors.primary : AppColors.border,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(description, style: const TextStyle(fontSize: 13, color: AppColors.textSoft)),
          ],
        ),
      ),
    );
  }
}
