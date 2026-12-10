import { ADHERENCE_TARGET_PERCENT, COMPLAINT_RECENT_DAYS, MISSED_DOSE_STREAK } from "../constants";
import { daysBetweenDays, formatInstantDate, jakartaDay } from "../time";
import type { Adherence, DoseState } from "./adherence";
import { recordLevel, type HealthRecord } from "./types";

// Aturan peringatan dashboard klinik (dokumen bagian 4.1). Ambangnya sama
// dengan aplikasi HP dan tersimpan di lib/constants.ts.

export type WarningTone = "danger" | "warn" | "info" | "primary";

export interface PatientWarning {
  code: "kepatuhan" | "dosis" | "tensi" | "gula" | "keluhan" | "kontrol";
  /** Label pendek untuk chip. */
  label: string;
  /** Kalimat penjelas, menyebut angkanya. */
  detail: string;
  tone: WarningTone;
}

export interface WarningInput {
  now: Date;
  adherence: Adherence;
  missedToday: DoseState[];
  consecutiveMissed: number;
  /** Catatan terbaru pasien, terbaru lebih dulu. */
  records: HealthRecord[];
  /** Jadwal kontrol yang tanggalnya sudah lewat dan belum ditandai selesai. */
  overdueVisitPlace?: string;
  overdueVisitDate?: Date;
}

/** Catatan terbaru dengan jenis tertentu, hanya jika masih dalam [days] hari. */
export function latestWithin(
  records: HealthRecord[],
  type: HealthRecord["type"],
  days: number,
  now: Date,
): HealthRecord | null {
  const today = jakartaDay(now);
  return (
    records.find(
      (record) => record.type === type && daysBetweenDays(jakartaDay(record.time), today) <= days,
    ) ?? null
  );
}

/** Semua peringatan yang sedang aktif untuk satu pasien. */
export function patientWarnings(input: WarningInput): PatientWarning[] {
  const warnings: PatientWarning[] = [];
  const { now } = input;

  if (input.adherence.percent !== null && input.adherence.percent < ADHERENCE_TARGET_PERCENT) {
    warnings.push({
      code: "kepatuhan",
      label: "Kepatuhan rendah",
      detail: `Kepatuhan 7 hari ${input.adherence.percent}% · di bawah ${ADHERENCE_TARGET_PERCENT}%`,
      tone: "warn",
    });
  }

  if (input.missedToday.length > 0) {
    warnings.push({
      code: "dosis",
      label: "Dosis terlewat",
      detail: `${input.missedToday.length} dosis hari ini lewat 1 jam tanpa jawaban`,
      tone: "danger",
    });
  } else if (input.consecutiveMissed >= MISSED_DOSE_STREAK) {
    warnings.push({
      code: "dosis",
      label: "Dosis terlewat",
      detail: `${input.consecutiveMissed} dosis terlewat berturut-turut`,
      tone: "danger",
    });
  }

  const tensi = latestWithin(input.records, "tensi", 7, now);
  if (tensi && tensi.systolic !== null && tensi.diastolic !== null) {
    const level = recordLevel(tensi);
    if (level === "tinggi") {
      warnings.push({
        code: "tensi",
        label: "Tensi tinggi",
        detail: `${tensi.systolic}/${tensi.diastolic} mmHg · ${formatInstantDate(tensi.time)}`,
        tone: "danger",
      });
    } else if (level === "rendah") {
      warnings.push({
        code: "tensi",
        label: "Tensi rendah",
        detail: `${tensi.systolic}/${tensi.diastolic} mmHg · ${formatInstantDate(tensi.time)}`,
        tone: "warn",
      });
    }
  }

  const sugar = latestWithin(input.records, "gulaDarah", 7, now);
  if (sugar?.sugar != null) {
    const level = recordLevel(sugar);
    if (level === "tinggi") {
      warnings.push({
        code: "gula",
        label: "Gula darah tinggi",
        detail: `${sugar.sugar} mg/dL · ${formatInstantDate(sugar.time)}`,
        tone: "danger",
      });
    } else if (level === "rendah") {
      warnings.push({
        code: "gula",
        label: "Gula darah rendah",
        detail: `${sugar.sugar} mg/dL · ${formatInstantDate(sugar.time)}`,
        tone: "warn",
      });
    }
  }

  const complaint = latestWithin(input.records, "keluhan", COMPLAINT_RECENT_DAYS, now);
  if (complaint) {
    warnings.push({
      code: "keluhan",
      label: "Keluhan baru",
      detail: `${complaint.note || "Keluhan tanpa catatan"} · ${formatInstantDate(complaint.time)}`,
      tone: "info",
    });
  }

  if (input.overdueVisitDate) {
    warnings.push({
      code: "kontrol",
      label: "Kontrol belum dikonfirmasi",
      detail: `${input.overdueVisitPlace || "Jadwal kontrol"} · ${formatInstantDate(input.overdueVisitDate)}`,
      tone: "primary",
    });
  }

  return warnings;
}
