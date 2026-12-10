/**
 * Batas dan ambang dashboard klinik.
 *
 * Angka-angka ini HARUS sama dengan aplikasi HP supaya pasien, keluarga, dan
 * klinik melihat penilaian yang sama (lihat lib/models/health_record.dart dan
 * lib/services/dose_log_service.dart). Jangan menulis ulang angkanya di
 * komponen: impor dari sini.
 */

/** Semua tanggal di dashboard klinik memakai zona waktu Indonesia Barat. */
export const CLINIC_TIME_ZONE = "Asia/Jakarta";

/** Tensi: tinggi mulai 140/90, rendah di bawah 90/60. */
export const BLOOD_PRESSURE = {
  highSystolic: 140,
  highDiastolic: 90,
  lowSystolic: 90,
  lowDiastolic: 60,
} as const;

/** Gula darah: tinggi mulai 200 mg/dL, rendah di bawah 70 mg/dL. */
export const BLOOD_SUGAR = {
  high: 200,
  low: 70,
  unit: "mg/dL",
} as const;

/** Kepatuhan 7 hari di bawah angka ini memicu peringatan (usulan dokumen). */
export const ADHERENCE_TARGET_PERCENT = 80;

/** Rentang perhitungan kepatuhan: satu minggu dan satu bulan. */
export const ADHERENCE_WINDOWS = { week: 7, month: 30 } as const;

/** Keluhan yang dicatat dalam rentang ini dianggap keluhan baru. */
export const COMPLAINT_RECENT_DAYS = 3;

/** Dosis dianggap terlewat setelah jam minum lewat 1 jam tanpa jawaban. */
export const DOSE_ANSWER_GRACE_MINUTES = 60;

/** Dua dosis terlewat berturut-turut juga memicu peringatan dosis terlewat. */
export const MISSED_DOSE_STREAK = 2;

/** Jumlah catatan kesehatan yang dimuat untuk tab catatan (30 hari). */
export const RECORD_WINDOW_DAYS = ADHERENCE_WINDOWS.month;

/**
 * Jadwal kontrol yang tanggalnya lewat tapi belum ditandai selesai memicu
 * peringatan "Kontrol belum dikonfirmasi" sampai sekian hari. Lebih lama dari
 * itu dianggap sudah tidak relevan (beranda juga hanya memuat 30 hari ke belakang).
 */
export const VISIT_UNCONFIRMED_DAYS = 30;

/** Jadwal kontrol baru tidak boleh dibuat untuk tanggal yang sudah lewat. */
export const VISIT_PAST_TOLERANCE_DAYS = 0;

/** Batas panjang isian formulir jadwal kontrol. */
export const VISIT_FIELD_LIMITS = { place: 120, doctor: 120, note: 500 } as const;
