import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/weekly_summary.dart';
import '../../services/weekly_summary_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Pita di beranda keluarga untuk ringkasan AI mingguan (AI-3).
///
/// Isinya 7 hari terakhir sampai kemarin. Saat pertama tampil setiap hari,
/// ringkasan dicari di HP dan server; jika belum ada, AI menyusunnya sekali
/// lalu menyimpannya.
class WeeklySummaryBanner extends StatefulWidget {
  const WeeklySummaryBanner({super.key, required this.patient, this.service});

  final AppUser patient;

  /// Diisi saat tes. Biasanya null (memakai [weeklySummaries]).
  final WeeklySummaryService? service;

  @override
  State<WeeklySummaryBanner> createState() => _WeeklySummaryBannerState();
}

class _WeeklySummaryBannerState extends State<WeeklySummaryBanner> {
  WeeklySummaryService get service => widget.service ?? weeklySummaries;
  late final AppLifecycleListener _lifecycle;

  void _ensure() => service.ensure(widget.patient.id, widget.patient.name);

  @override
  void initState() {
    super.initState();
    _ensure();
    // Aplikasi sering dibiarkan terbuka semalaman; besoknya periode berganti.
    _lifecycle = AppLifecycleListener(onResume: _ensure);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(WeeklySummaryBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patient.id != widget.patient.id) _ensure();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final state = service.stateOf(widget.patient.id);
        // Hari berganti saat layar terbuka.
        if (state == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensure();
          });
        }
        final period = state?.period ?? service.currentPeriod;
        final summary = state?.summary;

        return switch (state?.status ?? SummaryStatus.checking) {
          SummaryStatus.ready when summary != null => _Banner(
            icon: Icons.auto_awesome_rounded,
            text: 'Ringkasan AI ${period.label} siap',
            action: 'Baca',
            onTap: () => showWeeklySummary(context, widget.patient, summary),
          ),
          SummaryStatus.generating => _Banner(
            text: 'AI sedang menyusun ringkasan ${period.label}…',
            busy: true,
          ),
          SummaryStatus.noData => _Banner(
            icon: Icons.event_busy_rounded,
            text: 'Belum ada catatan minum ${period.label} untuk diringkas.',
            muted: true,
          ),
          SummaryStatus.failed => _Banner(
            icon: Icons.cloud_off_rounded,
            text: state?.error ?? 'Ringkasan belum bisa dibuat.',
            action: 'Coba lagi',
            muted: true,
            onTap: () => service.retry(widget.patient.id, widget.patient.name),
          ),
          _ => const _Banner(text: 'Memeriksa ringkasan 7 hari terakhir…', busy: true),
        };
      },
    );
  }
}

/// Pita bergaris gradasi.
class _Banner extends StatelessWidget {
  const _Banner({
    required this.text,
    this.icon,
    this.action,
    this.onTap,
    this.busy = false,
    this.muted = false,
  });

  final String text;
  final IconData? icon;
  final String? action;
  final VoidCallback? onTap;
  final bool busy;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = muted ? AppColors.textSoft : AppColors.primary;
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: muted ? null : const LinearGradient(colors: [AppColors.primaryLight, AppColors.pink]),
            color: muted ? AppColors.border : null,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18.5)),
            child: Row(
              children: [
                if (busy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.primary),
                  )
                else
                  Icon(icon, color: color, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    key: const Key('weekly-summary-banner'),
                    style: TextStyle(color: color, fontWeight: FontWeight.w600, height: 1.3),
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(width: 8),
                  Text(action!, style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lembar bawah berisi ringkasan AI mingguan.
void showWeeklySummary(BuildContext context, AppUser patient, WeeklySummary summary) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEFE9FF), Colors.white],
            stops: [0, 0.35],
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: WeeklySummaryView(patient: patient, summary: summary),
          ),
        ),
      ),
    ),
  );
}

/// Isi ringkasan: kalimat AI, angka dari aplikasi, dan saran.
class WeeklySummaryView extends StatelessWidget {
  const WeeklySummaryView({super.key, required this.patient, required this.summary});

  final AppUser patient;
  final WeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final percentColor = summary.percent >= 80
        ? AppColors.green
        : summary.percent >= 50
        ? AppColors.orange
        : AppColors.red;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.primaryGradient,
            boxShadow: [BoxShadow(color: Color(0x557C5CFC), blurRadius: 20, offset: Offset(0, 8))],
          ),
          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 30),
        ),
        const SizedBox(height: 16),
        const Text('Ringkasan AI', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Ringkasan untuk ', style: TextStyle(color: AppColors.textSoft)),
            Avatar(name: patient.name, size: 22),
            const SizedBox(width: 6),
            Text(patient.shortName, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(' · ${summary.period.label}', style: const TextStyle(color: AppColors.textSoft)),
          ],
        ),
        const SizedBox(height: 18),
        // Angka dihitung aplikasi dari catatan minum, bukan ditulis AI.
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${summary.taken} dari ${summary.total} dosis diminum',
                  key: const Key('weekly-summary-numbers'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusChip('${summary.percent}%', color: percentColor),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(summary.text, style: const TextStyle(fontSize: 15.5, height: 1.6)),
        if (summary.needsCheck.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.orange.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Periksa lagi',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.orange),
                ),
                const SizedBox(height: 4),
                for (final note in summary.needsCheck)
                  Text('• $note', style: const TextStyle(fontSize: 13.5, height: 1.4)),
                const Text(
                  'Pakai angka di kotak atas, yang dihitung langsung dari catatan minum.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSoft, height: 1.4),
                ),
              ],
            ),
          ),
        ],
        if (summary.suggestions.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Saran untuk keluarga', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 10),
          for (final tip in summary.suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tip, style: const TextStyle(height: 1.4))),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        Text(
          'Disusun AI dari catatan ${summary.period.label}. Bukan nasihat medis; '
          'untuk mengubah obat atau dosis, tanyakan ke dokter.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSoft),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
        ),
      ],
    );
  }
}
