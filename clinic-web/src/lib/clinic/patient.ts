import { RECORD_WINDOW_DAYS } from "../constants";
import { addDay, daysBetweenDays, jakartaDay } from "../time";
import {
  adherenceOf,
  consecutiveMissed,
  dosesOnDayWithStatus,
  dosesToday,
  indexDoseLogs,
  missedToday,
  scheduleActiveOn,
  type Adherence,
  type DoseState,
} from "./adherence";
import { nextVisitOf, unconfirmedVisits } from "./agenda";
import type { ClinicPatient, ControlVisit, DoseLog, HealthRecord, MedicationSchedule } from "./types";
import { patientWarnings, type PatientWarning } from "./warnings";

// Data satu pasien untuk halaman detail (K4).

export interface PatientDetail {
  patient: ClinicPatient;
  schedules: MedicationSchedule[];
  doseLogs: DoseLog[];
  records: HealthRecord[];
  visits: ControlVisit[];
}

export interface PatientSummary {
  now: Date;
  adherenceWeek: Adherence;
  adherenceMonth: Adherence;
  today: DoseState[];
  missedToday: DoseState[];
  consecutiveMissed: number;
  latestTensi: HealthRecord | null;
  latestSugar: HealthRecord | null;
  latestComplaint: HealthRecord | null;
  /** Jadwal obat yang berlaku hari ini. */
  activeSchedules: MedicationSchedule[];
  recordsWeek: HealthRecord[];
  recordsMonth: HealthRecord[];
  complaints: HealthRecord[];
  /** Riwayat kontrol (done), terbaru lebih dulu. */
  visitsDone: ControlVisit[];
  /** Jadwal mendatang, terdekat lebih dulu. */
  visitsUpcoming: ControlVisit[];
  overdueVisit: ControlVisit | null;
  nextVisit: ControlVisit | null;
  warnings: PatientWarning[];
}

/** Ringkasan semua angka yang dipakai tab detail pasien. */
export function summarizePatient(detail: PatientDetail, now: Date): PatientSummary {
  const logsByKey = indexDoseLogs(detail.doseLogs);
  const today = jakartaDay(now);
  const records = [...detail.records].sort((a, b) => b.time.getTime() - a.time.getTime());

  const latestOf = (type: HealthRecord["type"]) => records.find((record) => record.type === type) ?? null;
  const within = (record: HealthRecord, days: number) => daysBetweenDays(jakartaDay(record.time), today) < days;

  const visits = [...detail.visits].sort((a, b) => a.date.getTime() - b.date.getTime());
  const visitsUpcoming = visits.filter((visit) => !visit.done);
  // Dinilai per hari (WIB), sama dengan agenda K5 dan daftar pasien K2/K3.
  const overdueVisit = unconfirmedVisits(visits, now)[0] ?? null;
  const nextVisit = nextVisitOf(visits, now);

  const summary = {
    now,
    adherenceWeek: adherenceOf(detail.schedules, logsByKey, 7, now),
    adherenceMonth: adherenceOf(detail.schedules, logsByKey, 30, now),
    today: dosesToday(detail.schedules, logsByKey, now),
    missedToday: missedToday(detail.schedules, logsByKey, now),
    consecutiveMissed: consecutiveMissed(detail.schedules, logsByKey, now),
    latestTensi: latestOf("tensi"),
    latestSugar: latestOf("gulaDarah"),
    latestComplaint: latestOf("keluhan"),
    activeSchedules: detail.schedules.filter((schedule) => scheduleActiveOn(schedule, today)),
    recordsWeek: records.filter((record) => within(record, 7)),
    recordsMonth: records.filter((record) => within(record, RECORD_WINDOW_DAYS)),
    complaints: records.filter((record) => record.type === "keluhan"),
    visitsDone: visits.filter((visit) => visit.done).sort((a, b) => b.date.getTime() - a.date.getTime()),
    visitsUpcoming,
    overdueVisit,
    nextVisit,
  };

  return {
    ...summary,
    warnings: patientWarnings({
      now,
      adherence: summary.adherenceWeek,
      missedToday: summary.missedToday,
      consecutiveMissed: summary.consecutiveMissed,
      records: summary.recordsWeek,
      overdueVisitPlace: summary.overdueVisit?.place,
      overdueVisitDate: summary.overdueVisit?.date,
    }),
  };
}

/** Jadwal obat yang tampil di tab obat: yang masih berlaku, lalu yang akan datang. */
export function schedulesForTab(schedules: MedicationSchedule[], now: Date): {
  active: MedicationSchedule[];
  earlier: MedicationSchedule[];
} {
  const today = jakartaDay(now);
  const active = schedules.filter((schedule) => scheduleActiveOn(schedule, today));
  const earlier = schedules
    .filter((schedule) => daysBetweenDays(today, schedule.endDate) < 0)
    .sort((a, b) => b.endDate.getTime() - a.endDate.getTime());
  return { active: active.sort((a, b) => a.medicineName.localeCompare(b.medicineName)), earlier };
}

/** Dosis terlewat terbaru, untuk daftar di tab obat. */
export function recentMissedDoses(
  schedules: MedicationSchedule[],
  logsByKey: ReturnType<typeof indexDoseLogs>,
  now: Date,
  days = 7,
): DoseState[] {
  const today = jakartaDay(now);
  const missed: DoseState[] = [];
  for (let back = 0; back < days; back++) {
    const states = dosesOnDayWithStatus(schedules, logsByKey, addDay(today, -back), now);
    missed.push(...states.filter((state) => state.status === "terlewat"));
  }
  return missed;
}
