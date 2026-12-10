import { ADHERENCE_TARGET_PERCENT, COMPLAINT_RECENT_DAYS, MISSED_DOSE_STREAK } from "../constants";
import {
  daysBetweenDays,
  formatInstantTime,
  instantWhenLabel,
  jakartaDay,
  shortMonthName,
  shortWeekdayName,
} from "../time";
import type { Adherence, DoseState } from "./adherence";
import { recordLevel, recordValue, type ControlVisit, type HealthRecord, type MedicationSchedule } from "./types";
import { latestWithin } from "./warnings";

// Aturan peringatan "Perlu ditindaklanjuti" (fitur K3), bagian 4.1 rencana
// dashboard klinik.
//
// KAPAN peringatan muncul sama persis dengan lib/clinic/warnings.ts (halaman
// detail pasien, K4): perhitungan dosis dan kepatuhan (adherence.ts), ambang
// (lib/constants.ts), dan penilaian jadwal kontrol (agenda.ts) dipakai
// bersama. Di sini setiap peringatan diberi bobot untuk mengurutkan pasien,
// dan penjelasannya dibuat ringkas untuk daftar.

export type AlertKind =
  | "tensi"
  | "gulaDarah"
  | "dosisTerlewat"
  | "keluhanBaru"
  | "kepatuhanRendah"
  | "kontrolBelumSelesai";

/** Makin besar makin mendesak. Dipakai untuk mengurutkan pasien. */
export const ALERT_WEIGHT: Record<AlertKind, number> = {
  tensi: 4,
  gulaDarah: 4,
  dosisTerlewat: 3,
  keluhanBaru: 2,
  kepatuhanRendah: 2,
  kontrolBelumSelesai: 1,
};

/** Catatan tensi dan gula darah yang dinilai: 7 hari terakhir, sama dengan detail pasien. */
const READING_DAYS = 7;

export interface PatientAlert {
  kind: AlertKind;
  /** Judul singkat untuk label, contoh "Tensi tinggi". */
  title: string;
  /** Penjelasan satu kalimat, contoh "150/95 mmHg · Hari ini, 07.15". */
  detail: string;
  weight: number;
}

/** Hasil hitung satu pasien yang sudah menyetujui klinik. */
export interface PatientFacts {
  now: Date;
  /** Kepatuhan 7 hari. */
  adherence: Adherence;
  /** Dosis hari ini yang terlewat, urut jam. */
  missedToday: DoseState[];
  /** Jumlah dosis terakhir yang terlewat berturut-turut. */
  consecutiveMissed: number;
  /** Dosis terlewat paling akhir (untuk penjelasan dosis berturut-turut). */
  lastMissed?: DoseState;
  /** Catatan kesehatan 7 hari terakhir, terbaru lebih dulu. */
  records: HealthRecord[];
  /** Jadwal kontrol yang lewat dan belum ditandai selesai, terbaru lebih dulu. */
  unconfirmedVisits: ControlVisit[];
}

/** Fakta pasien tanpa masalah apa pun; berguna untuk tes. */
export const NO_FACTS: Omit<PatientFacts, "now"> = {
  adherence: { taken: 0, total: 0, percent: null },
  missedToday: [],
  consecutiveMissed: 0,
  records: [],
  unconfirmedVisits: [],
};

function alert(kind: AlertKind, title: string, detail: string): PatientAlert {
  return { kind, title, detail, weight: ALERT_WEIGHT[kind] };
}

/** "Amlodipin 5 mg" */
export function medicineLabel(schedule: MedicationSchedule): string {
  return [schedule.medicineName, schedule.strength].filter(Boolean).join(" ");
}

/** "Amlodipin 5 mg (07.00), Metformin 500 mg (07.00)" */
function doseList(doses: DoseState[]): string {
  return doses
    .map((dose) => `${medicineLabel(dose.occurrence.schedule)} (${formatInstantTime(dose.occurrence.dueAt)})`)
    .join(", ");
}

/** "Sel, 1 Des" */
function shortDate(instant: Date): string {
  const day = jakartaDay(instant);
  return `${shortWeekdayName(day)}, ${day.getUTCDate()} ${shortMonthName(day)}`;
}

function missedDoseAlert({ missedToday, consecutiveMissed, lastMissed, now }: PatientFacts): PatientAlert | null {
  if (missedToday.length > 0) {
    return alert("dosisTerlewat", "Dosis terlewat", `Hari ini tidak dijawab: ${doseList(missedToday)}`);
  }
  if (consecutiveMissed >= MISSED_DOSE_STREAK) {
    const last = lastMissed
      ? `, terakhir ${medicineLabel(lastMissed.occurrence.schedule)} (${instantWhenLabel(lastMissed.occurrence.dueAt, now)})`
      : "";
    return alert("dosisTerlewat", "Dosis terlewat", `${consecutiveMissed} dosis berturut-turut tidak dijawab${last}`);
  }
  return null;
}

/** Penilaian angka terbaru. Jika angka terakhir sudah normal, tidak ada peringatan. */
function readingAlert({ records, now }: PatientFacts, type: "tensi" | "gulaDarah"): PatientAlert | null {
  const latest = latestWithin(records, type, READING_DAYS, now);
  if (!latest) return null;
  const level = recordLevel(latest);
  if (level !== "tinggi" && level !== "rendah") return null;
  const name = type === "tensi" ? "Tensi" : "Gula darah";
  const unit = type === "tensi" ? "mmHg" : "mg/dL";
  return alert(type, `${name} ${level}`, `${recordValue(latest)} ${unit} · ${instantWhenLabel(latest.time, now)}`);
}

function adherenceAlert({ adherence }: PatientFacts): PatientAlert | null {
  const { taken, total, percent } = adherence;
  if (percent === null || percent >= ADHERENCE_TARGET_PERCENT) return null;
  return alert(
    "kepatuhanRendah",
    "Kepatuhan rendah",
    `${percent}% obat diminum dalam 7 hari (${taken} dari ${total} dosis)`,
  );
}

function complaintAlert({ records, now }: PatientFacts): PatientAlert | null {
  // Batasnya sama dengan latestWithin(..., "keluhan", COMPLAINT_RECENT_DAYS) di detail pasien.
  const today = jakartaDay(now);
  const recent = records.filter(
    (record) =>
      record.type === "keluhan" && daysBetweenDays(jakartaDay(record.time), today) <= COMPLAINT_RECENT_DAYS,
  );
  if (recent.length === 0) return null;
  const [latest] = recent;
  const note = latest.note ? `“${latest.note}”` : "Keluhan tanpa catatan";
  const more = recent.length > 1 ? ` · +${recent.length - 1} keluhan lain` : "";
  return alert("keluhanBaru", "Keluhan baru", `${note} · ${instantWhenLabel(latest.time, now)}${more}`);
}

function unconfirmedVisitAlert({ unconfirmedVisits }: PatientFacts): PatientAlert | null {
  if (unconfirmedVisits.length === 0) return null;
  const [latest] = unconfirmedVisits;
  const more = unconfirmedVisits.length > 1 ? ` · +${unconfirmedVisits.length - 1} jadwal lain` : "";
  return alert(
    "kontrolBelumSelesai",
    "Kontrol belum dikonfirmasi",
    `${latest.place || "Jadwal kontrol"} · ${shortDate(latest.date)}, belum ditandai selesai${more}`,
  );
}

/** Semua peringatan satu pasien, yang paling mendesak lebih dulu. */
export function alertsFor(facts: PatientFacts): PatientAlert[] {
  return [
    readingAlert(facts, "tensi"),
    readingAlert(facts, "gulaDarah"),
    missedDoseAlert(facts),
    complaintAlert(facts),
    adherenceAlert(facts),
    unconfirmedVisitAlert(facts),
  ]
    .filter((item): item is PatientAlert => item !== null)
    .sort((a, b) => b.weight - a.weight);
}
