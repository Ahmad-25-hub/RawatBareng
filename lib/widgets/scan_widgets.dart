import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// Warna tanda "periksa lagi" untuk kolom hasil pindai etiket (AI-1).
abstract final class ScanColors {
  static const fill = Color(0xFFFFF6DB);
  static const border = Color(0xFFF2B53A);
  static const text = Color(0xFF8A5A00);
}

/// Kartu di atas formulir obat baru: pindai etiket, atau ringkasan hasilnya.
class ScanLabelCard extends StatelessWidget {
  const ScanLabelCard({
    super.key,
    required this.onScan,
    this.scannedName,
    this.notes = const [],
    this.caution,
    this.checkCount = 0,
  });

  final VoidCallback onScan;

  /// Nama obat yang terbaca. Null kalau belum memindai.
  final String? scannedName;
  final List<String> notes;
  final String? caution;

  /// Jumlah kolom yang masih bertanda kuning.
  final int checkCount;

  @override
  Widget build(BuildContext context) {
    final name = scannedName;
    if (name == null) {
      return AppCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                SoftIcon(
                  Icons.document_scanner_outlined,
                  color: AppColors.primary,
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pindai etiket obat',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Foto etiket dari apotek, formulir terisi otomatis. '
                        'Atau isi sendiri di bawah.',
                        style: TextStyle(color: AppColors.textSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              key: const Key('scan-label-button'),
              onPressed: onScan,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Foto etiket'),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SoftIcon(
                Icons.auto_awesome_rounded,
                color: AppColors.green,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Terisi dari etiket',
                      style: TextStyle(color: AppColors.textSoft),
                    ),
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            checkCount > 0
                ? 'Periksa semua kolom sebelum menyimpan, terutama '
                      '$checkCount kolom bertanda kuning.'
                : 'Periksa semua kolom sebelum menyimpan. AI bisa salah baca.',
            style: const TextStyle(height: 1.4),
          ),
          for (final note in notes.take(4))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '• $note',
                style: const TextStyle(color: AppColors.textSoft, height: 1.4),
              ),
            ),
          if (caution != null) ...[
            const SizedBox(height: 12),
            InfoNote(icon: Icons.local_pharmacy_outlined, text: caution!),
          ],
          const SizedBox(height: 4),
          TextButton.icon(
            key: const Key('scan-again-button'),
            onPressed: onScan,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Pindai ulang'),
          ),
        ],
      ),
    );
  }
}

/// Bingkai kuning untuk kolom hasil pindai yang perlu diperiksa pengguna.
/// Kalau [active] false, [child] ditampilkan apa adanya.
class NeedsCheck extends StatelessWidget {
  const NeedsCheck({
    super.key,
    required this.id,
    required this.active,
    required this.child,
    this.hint = 'Kurang jelas di etiket. Periksa lagi.',
  });

  /// Dipakai untuk kunci widget saat tes, misalnya `needs-check-name`.
  final String id;
  final bool active;
  final Widget child;
  final String hint;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    return Container(
      key: ValueKey('needs-check-$id'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: ScanColors.fill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ScanColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.visibility_outlined,
                  size: 16,
                  color: ScanColors.text,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hint,
                    style: const TextStyle(
                      color: ScanColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
