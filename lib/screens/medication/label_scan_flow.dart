import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/label_scan.dart';
import '../../services/ai_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Obat yang dipilih dari hasil pindai, beserta catatan untuk formulir.
class ScanOutcome {
  const ScanOutcome({
    required this.medicine,
    this.notes = const [],
    this.caution,
  });

  final ScannedMedicine medicine;
  final List<String> notes;
  final String? caution;
}

/// Membuka alur pindai dan mengembalikan obat yang dipilih, atau null.
typedef LabelScanner = Future<ScanOutcome?> Function(BuildContext context);

/// Mengambil foto dari kamera atau galeri. Null kalau pengguna batal.
typedef PickPhoto = Future<Uint8List?> Function(ImageSource source);

/// Foto diperkecil di HP sebelum dikirim: cukup untuk dibaca AI, hemat kuota.
Future<Uint8List?> pickLabelPhoto(ImageSource source) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1024,
    maxHeight: 1024,
    imageQuality: 85,
    requestFullMetadata: false,
  );
  return file?.readAsBytes();
}

/// Alur fitur AI-1 Pindai etiket:
/// pilih kamera/galeri → AI membaca foto → pilih obat (kalau lebih dari satu).
///
/// Mengembalikan null kalau pengguna batal atau AI gagal. Pesannya sudah
/// ditampilkan, dan formulir manual tetap bisa dipakai.
Future<ScanOutcome?> scanMedicineLabel(
  BuildContext context, {
  AiService? ai,
  PickPhoto pickPhoto = pickLabelPhoto,
}) async {
  final service = ai ?? aiService;
  while (true) {
    if (!context.mounted) return null;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _PhotoSourceSheet(),
    );
    if (source == null || !context.mounted) return null;

    final Uint8List? picked;
    try {
      picked = await pickPhoto(source);
    } on PlatformException catch (e) {
      if (context.mounted) {
        showMessage(
          context,
          e.code.contains('access_denied')
              ? 'Izin kamera atau galeri ditolak. Izinkan di pengaturan HP.'
              : 'Foto tidak bisa dibuka. Coba lagi.',
        );
      }
      return null;
    }
    if (picked == null || !context.mounted) return null;
    final photo = picked;

    // Galat langsung ditangkap di sini, sebelum dialog sempat dibuat.
    final request = service
        .scanLabel(photo)
        .then(
          (result) => _ScanReply(result: result),
          onError: (Object error) => _ScanReply(error: error),
        );
    final reply = await showDialog<_ScanReply>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ScanningDialog(request: request),
    );
    if (reply == null || !context.mounted) return null;

    final error = reply.error;
    if (error != null) {
      showMessage(
        context,
        error is AiException
            ? error.message
            : 'Etiket belum bisa dibaca. Silakan isi secara manual.',
      );
      return null;
    }

    final result = reply.result!;
    if (result.medicines.isEmpty) {
      final retry = await _askRetry(context, result.notes);
      if (retry) continue;
      return null;
    }

    final medicine = result.medicines.length == 1
        ? result.medicines.single
        : await showModalBottomSheet<ScannedMedicine>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (_) => _ChooseMedicineSheet(result: result),
          );
    if (medicine == null) return null;
    return ScanOutcome(
      medicine: medicine,
      notes: result.notes,
      caution: result.caution,
    );
  }
}

/// Etiket tidak terbaca sama sekali: tawarkan foto ulang.
Future<bool> _askRetry(BuildContext context, List<String> notes) async {
  final retry = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(
        'Etiket belum terbaca',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final note in notes.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('• $note'),
            ),
          const Text(
            'Foto dari dekat dengan cahaya terang, dan pastikan tulisan '
            'tidak terpotong.',
            style: TextStyle(color: AppColors.textSoft),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Isi manual'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Foto ulang'),
        ),
      ],
    ),
  );
  return retry ?? false;
}

class _PhotoSourceSheet extends StatelessWidget {
  const _PhotoSourceSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Pindai etiket obat',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            const _Tip(
              icon: Icons.center_focus_strong_rounded,
              text: 'Foto dari dekat, tulisan jelas dan tidak terpotong.',
            ),
            const _Tip(
              icon: Icons.wb_sunny_outlined,
              text: 'Cari tempat yang terang, hindari pantulan cahaya.',
            ),
            const _Tip(
              icon: Icons.privacy_tip_outlined,
              text: 'Tutupi nama pasien di etiket bila ada.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('scan-camera-button'),
              onPressed: () => Navigator.pop(context, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Ambil foto'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('scan-gallery-button'),
              onPressed: () => Navigator.pop(context, ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Pilih dari galeri'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.textSoft),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hasil atau galat dari AI, dikirim balik oleh dialog tunggu.
class _ScanReply {
  const _ScanReply({this.result, this.error});

  final LabelScanResult? result;
  final Object? error;
}

/// Dialog tunggu selama AI membaca foto. Biasanya beberapa detik, tetapi
/// bisa sampai 2 menit saat AI ramai, jadi pengguna selalu bisa memilih isi manual.
class _ScanningDialog extends StatefulWidget {
  const _ScanningDialog({required this.request});

  final Future<_ScanReply> request;

  @override
  State<_ScanningDialog> createState() => _ScanningDialogState();
}

class _ScanningDialogState extends State<_ScanningDialog> {
  late final Timer _ticker;
  int seconds = 0;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => seconds++),
    );
    widget.request.then(_close);
  }

  void _close(_ScanReply reply) {
    if (mounted) Navigator.pop(context, reply);
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = seconds < 15
        ? 'Biasanya beberapa detik.'
        : 'AI sedang ramai, masih mencoba…';
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            const Text(
              'Membaca etiket…',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '$status ($seconds detik)',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSoft),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('scan-cancel-button'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal, isi manual'),
          ),
        ],
      ),
    );
  }
}

/// Etiket berisi lebih dari satu obat: pilih satu untuk formulir ini.
class _ChooseMedicineSheet extends StatelessWidget {
  const _ChooseMedicineSheet({required this.result});

  final LabelScanResult result;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Text(
              '${result.medicines.length} obat terbaca',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pilih satu obat untuk jadwal ini. Obat lainnya bisa ditambah '
              'dengan memindai etiket lagi.',
              style: TextStyle(color: AppColors.textSoft),
            ),
            if (result.caution != null) ...[
              const SizedBox(height: 12),
              InfoNote(
                icon: Icons.local_pharmacy_outlined,
                text: result.caution!,
              ),
            ],
            const SizedBox(height: 12),
            for (final medicine in result.medicines)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => Navigator.pop(context, medicine),
                  child: Row(
                    children: [
                      const SoftIcon(
                        Icons.medication_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medicine.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              medicine.summary,
                              style: const TextStyle(color: AppColors.textSoft),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSoft,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
