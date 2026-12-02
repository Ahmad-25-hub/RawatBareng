import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/account_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

void openLinkPatient(BuildContext context) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => const LinkPatientScreen()));
}

/// Keluarga memasukkan kode undangan dari pasien.
class LinkPatientScreen extends StatefulWidget {
  const LinkPatientScreen({super.key});

  @override
  State<LinkPatientScreen> createState() => _LinkPatientScreenState();
}

class _LinkPatientScreenState extends State<LinkPatientScreen> {
  final codeController = TextEditingController();
  String? error;

  Future<void> submit() async {
    final result = await accounts.requestLink(codeController.text);
    if (!mounted) return;
    if (result != null) {
      setState(() => error = result);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Permintaan terkirim. Tunggu persetujuan pasien ya.')),
    );
  }

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Tautkan pasien')),
      body: PageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 12),
              const Center(child: SoftIcon(Icons.link_rounded, color: AppColors.primary, size: 88)),
              const SizedBox(height: 24),
              const Text(
                'Masukkan kode undangan',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Minta pasien membuka menu Keluarga di aplikasinya, '
                'lalu kirimkan kode 6 karakter kepadamu.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: AppColors.textSoft, height: 1.5),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: codeController,
                textAlign: TextAlign.center,
                maxLength: 6,
                textCapitalization: TextCapitalization.characters,
                // Huruf otomatis dijadikan kapital
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (oldValue, newValue) => newValue.copyWith(text: newValue.text.toUpperCase()),
                  ),
                ],
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 8,
                  color: AppColors.primary,
                ),
                decoration: InputDecoration(
                  hintText: 'ABC123',
                  counterText: '',
                  errorText: error,
                ),
                onChanged: (_) {
                  if (error != null) setState(() => error = null);
                },
                onSubmitted: (_) => submit(),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: submit, child: const Text('Kirim permintaan')),
              const SizedBox(height: 24),
              const InfoNote(
                icon: Icons.lock_outline_rounded,
                text: 'Data pasien baru terlihat setelah pasien menyetujui permintaanmu.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
