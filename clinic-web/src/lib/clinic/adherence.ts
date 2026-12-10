import { ADHERENCE_WINDOWS, DOSE_ANSWER_GRACE_MINUTES } from "../constants";
import { addDay, dayKey, jakartaDay, jakartaInstant } from "../time";
import {
  isFinalDoseStatus,
  uniqueTimes,
  type DoseLog,
  type DoseStatus,
  type MedicationSchedule,
} from "./types";

// Perhitungan kepatuhan minum obat.
//
// Aturannya sama dengan lib/services/dose_log_service.dart di aplikasi HP:
// - Satu dosis dihitung setelah statusnya final (sudah, dilewati, terlewat).
// - Dosis yang jamnya belum tiba (atau baru lewat < 1 jam) tidak menurunkan
//   angka kepatuhan.
// - Kunci dosis memakai format D2/D4: `<id jadwal>|yyyy-mm-dd|HH:mm` (WIB).

/** Satu kejadian minum obat yang seharusnya terjadi. */
export interface DoseOccurrence {
  doseKey: string;
  schedule: MedicationSchedule;
  day: Date;
  /** Saat dosis seharusnya diminum (instant). */
  dueAt: Date;
  hour: number;
  minute: number;
}

/** Kejadian minum obat beserta jawaban pasien dan statusnya. */
export interface DoseState {
  occurrence: DoseOccurrence;
  log: DoseLog | null;
  status: DoseStatus;
}

export interface Adherence {
  taken: number;
  total: number;
  /** null jika belum ada dosis yang bisa dihitung. */
  percent: number | null;
}

export function adherencePercent(adherence: Adherence): string {
  return adherence.percent === null ? "Belum ada data" : `${adherence.percent}%`;
}

/** Jadwal berlaku pada hari tersebut (tanggal mulai selesai inklusif). */
export function scheduleActiveOn(schedule: MedicationSchedule, day: Date): boolean {
  return day.getTime() >= schedule.startDate.getTime() && day.getTime() <= schedule.endDate.getTime();
}

function doseKeyOf(scheduleId: string, day: Date, hour: number, minute: number): string {
  return `${scheduleId}|${dayKey(day)}|${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;
}

/** Semua dosis yang seharusnya pada satu hari, urut jam. */
export function dosesOnDay(schedules: MedicationSchedule[], day: Date): DoseOccurrence[] {
  return schedules
    .filter((schedule) => scheduleActiveOn(schedule, day))
    .flatMap((schedule) =>
      uniqueTimes(schedule.times).map((time) => ({
        doseKey: doseKeyOf(schedule.id, day, time.hour, time.minute),
        schedule,
        day,
        dueAt: jakartaInstant(day, time.hour, time.minute),
        hour: time.hour,
        minute: time.minute,
      })),
    )
    .sort((a, b) => a.dueAt.getTime() - b.dueAt.getTime());
}

/** Status satu dosis pada waktu [now], sama dengan `statusOf` di aplikasi HP. */
export function doseStatus(occurrence: DoseOccurrence, log: DoseLog | null, now: Date): DoseStatus {
  if (log && isFinalDoseStatus(log.status)) return log.status;
  // Jika pasien menunda setelah jamnya, batas waktu dihitung dari saat menunda.
  const askedAt = log && log.answeredAt.getTime() > occurrence.dueAt.getTime() ? log.answeredAt : occurrence.dueAt;
  if (now.getTime() > askedAt.getTime() + DOSE_ANSWER_GRACE_MINUTES * 60_000) return "terlewat";
  return log?.status ?? "belum";
}

export function indexDoseLogs(logs: DoseLog[]): Map<string, DoseLog> {
  return new Map(logs.map((log) => [log.doseKey, log]));
}

/** Dosis satu hari beserta statusnya. */
export function dosesOnDayWithStatus(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  day: Date,
  now: Date,
): DoseState[] {
  return dosesOnDay(schedules, day).map((occurrence) => {
    const log = logsByKey.get(occurrence.doseKey) ?? null;
    return { occurrence, log, status: doseStatus(occurrence, log, now) };
  });
}

/** Dosis hari ini (WIB), urut jam. */
export function dosesToday(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  now: Date,
): DoseState[] {
  return dosesOnDayWithStatus(schedules, logsByKey, jakartaDay(now), now);
}

/**
 * Kepatuhan [days] hari terakhir termasuk hari ini. Hanya dosis final yang
 * dihitung, jadi obat yang jamnya belum tiba tidak menurunkan angka.
 */
export function adherenceOf(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  days: number,
  now: Date,
): Adherence {
  const today = jakartaDay(now);
  let taken = 0;
  let total = 0;
  for (let back = 0; back < days; back++) {
    for (const state of dosesOnDayWithStatus(schedules, logsByKey, addDay(today, -back), now)) {
      if (!isFinalDoseStatus(state.status)) continue;
      total++;
      if (state.status === "sudah") taken++;
    }
  }
  return { taken, total, percent: total === 0 ? null : Math.round((taken * 100) / total) };
}

/** Dosis terlewat hari ini. */
export function missedToday(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  now: Date,
): DoseState[] {
  return dosesToday(schedules, logsByKey, now).filter((state) => state.status === "terlewat");
}

/**
 * Berapa kali terlewat berturut-turut, dihitung dari dosis final terakhir
 * mundur ke belakang. Dosis yang belum waktunya diabaikan.
 */
export function consecutiveMissed(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  now: Date,
  days = ADHERENCE_WINDOWS.week,
): number {
  const today = jakartaDay(now);
  const states: DoseState[] = [];
  for (let back = 0; back < days; back++) {
    states.push(...dosesOnDayWithStatus(schedules, logsByKey, addDay(today, -back), now));
  }
  states.sort((a, b) => b.occurrence.dueAt.getTime() - a.occurrence.dueAt.getTime());

  let streak = 0;
  for (const state of states) {
    if (!isFinalDoseStatus(state.status)) continue;
    if (state.status !== "terlewat") break;
    streak++;
  }
  return streak;
}

/** Kepatuhan 7 dan 30 hari sekaligus. */
export function adherenceWindows(
  schedules: MedicationSchedule[],
  logsByKey: Map<string, DoseLog>,
  now: Date,
): { week: Adherence; month: Adherence } {
  return {
    week: adherenceOf(schedules, logsByKey, ADHERENCE_WINDOWS.week, now),
    month: adherenceOf(schedules, logsByKey, ADHERENCE_WINDOWS.month, now),
  };
}
