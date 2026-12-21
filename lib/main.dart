import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/app_user.dart';
import 'models/family_link.dart';
import 'models/medication_reminder.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/family/family_shell.dart';
import 'screens/patient/patient_shell.dart';
import 'services/account_service.dart';
import 'services/clinic_link_service.dart';
import 'services/control_service.dart';
import 'services/doctor_report_service.dart';
import 'services/dose_log_service.dart';
import 'services/elderly_mode_service.dart';
import 'services/health_record_service.dart';
import 'services/medication_reminder_service.dart';
import 'services/medication_schedule_service.dart';
import 'services/medicine_stock_service.dart';
import 'services/weekly_summary_service.dart';
import 'supabase_config.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!SupabaseConfig.isSet) {
    runApp(const _MissingConfigApp());
    return;
  }
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  await accounts.init();
  await elderlyMode.init();
  await controls.init();
  await healthRecords.init();

  // Jadwal obat (D2) dibaca lebih dulu. Stok (D5) memakainya untuk
  // menghitung perkiraan habis, dan pengingat (D3) disusun dari jadwal yang
  // sama setiap aplikasi dibuka.
  await medicationSchedules.init();
  await doseLogs.init();
  // Salinan AI-3 dan AI-4 dibaca sebelum akun disambungkan, supaya
  // pemeriksaan pemilik data (useAccount) berlaku sejak aplikasi dibuka.
  await weeklySummaries.init();
  await doctorReports.init();
  await connectAccountData();
  await medicineStocks.init();
  await medicationReminders.init();
  connectMedicationFeatures();

  runApp(const RawatBarengApp());
}

/// Data yang sudah di Supabase (D2 jadwal obat, D4 catat minum, D6 jadwal
/// kontrol, D7 catatan kesehatan) ikut berganti
/// setiap akun masuk/keluar, diambil ulang saat tautan keluarga berubah, dan
/// saat aplikasi dibuka kembali (sekalian mengirim jawaban yang tertunda
/// karena offline).
Future<void> connectAccountData() async {
  Future<void> useCurrentAccount() async {
    final id = accounts.currentUser?.id;
    await medicationSchedules.useAccount(id);
    await doseLogs.useAccount(id);
    await healthRecords.useAccount(id);
    await controls.useAccount(id);
    await weeklySummaries.useAccount(id);
    await doctorReports.useAccount(id);
    // "Klinik saya" hanya untuk pasien. Tidak ditunggu, supaya aplikasi
    // tidak tertahan saat internet lambat.
    final user = accounts.currentUser;
    unawaited(clinicLinks.useAccount(user != null && user.role == Role.pasien ? user.id : null));
    prepareWeeklySummary();
    prepareDoctorReport();
  }

  await useCurrentAccount();
  accounts.addListener(() => unawaited(useCurrentAccount()));
  AppLifecycleListener(
    onResume: () {
      unawaited(medicationSchedules.refresh());
      unawaited(doseLogs.refresh());
      unawaited(healthRecords.refresh());
      unawaited(controls.refresh());
      unawaited(clinicLinks.refresh());
      prepareWeeklySummary();
      prepareDoctorReport();
    },
  );
}

/// AI-3: HP pasien yang punya keluarga ikut menyiapkan ringkasan mingguan
/// begitu minggunya selesai, karena HP pasien punya data stok (D5) yang tidak
/// ada di HP keluarga. Jika keluarga lebih dulu membuatnya, ringkasan itu yang
/// dipakai. Paling banyak sekali per minggu, dan tidak ditunggu.
void prepareWeeklySummary() {
  final user = accounts.currentUser;
  if (user == null || user.role != Role.pasien) return;
  if (accounts.linkedUsers(LinkStatus.disetujui).isEmpty) return;
  unawaited(weeklySummaries.ensure(user.id, user.name));
}

/// AI-4: mulai H-3 sebelum kontrol, HP pasien menyiapkan laporan untuk dokter
/// (dokumen konsep: "H-3 sebelum kontrol, aplikasi menyiapkan laporan satu
/// halaman"). Keluarga memicunya saat membuka halaman jadwal kontrol.
/// Paling banyak sekali per kontrol, dan tidak ditunggu.
void prepareDoctorReport() {
  final user = accounts.currentUser;
  if (user == null || user.role != Role.pasien) return;
  final next = controls.nextOf(user.id);
  if (next != null && doctorReports.isDue(next)) unawaited(doctorReports.ensure(next));
}

/// Setiap jadwal obat (D2) ditambah, diubah, atau dihapus, perkiraan stok
/// (D5) dihitung ulang dan pengingat (D3) disusun ulang supaya jam yang baru
/// langsung terpasang dan jadwal yang dihapus tidak berbunyi lagi.
void connectMedicationFeatures() {
  medicationSchedules.addListener(() {
    medicineStocks.refresh();
    unawaited(medicationReminders.syncAll());
  });

  // Dosis yang tetap tidak dijawab setelah pengingat kedua (D3) dicatat
  // terlewat oleh catat minum (D4). Event yang muncul sebelum aplikasi siap
  // ada di daftar unansweredDoses, event baru datang lewat stream.
  for (final event in List.of(medicationReminders.unansweredDoses)) {
    unawaited(markDoseMissed(event));
  }
  medicationReminders.unansweredReminders.listen(markDoseMissed);
}

Future<void> markDoseMissed(UnansweredDose event) async {
  await doseLogs.markMissed(event.doseKey, event.patientId);
  await medicationReminders.acknowledgeUnanswered(event.doseKey);
}

class RawatBarengApp extends StatelessWidget {
  const RawatBarengApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RawatBareng',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Kalender, jam, dan tombol bawaan memakai bahasa Indonesia.
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Mode lansia (D8): semua huruf di semua layar diperbesar.
      builder: (context, child) => ListenableBuilder(
        listenable: Listenable.merge([accounts, elderlyMode]),
        builder: (context, _) {
          final user = accounts.currentUser;
          final bigText = user != null && user.role == Role.pasien && elderlyMode.isOn(user.id);
          if (!bigText) return child!;
          return MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(ElderlyModeService.textScale)),
            child: child!,
          );
        },
      ),
      // Layar utama berganti otomatis saat pengguna masuk atau keluar.
      home: ListenableBuilder(
        listenable: accounts,
        builder: (context, _) {
          final user = accounts.currentUser;
          if (user == null) return const WelcomeScreen();
          if (user.role == Role.pasien) {
            return PatientShell(key: ValueKey(user.id));
          }
          return FamilyShell(key: ValueKey(user.id));
        },
      ),
    );
  }
}

/// Ditampilkan jika aplikasi dijalankan tanpa `--dart-define-from-file=.env`.
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'Supabase belum diatur.\n\n'
              'Salin .env.example menjadi .env, isi URL dan publishable key, '
              'lalu jalankan:\n'
              'flutter run --dart-define-from-file=.env',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
