import { ADHERENCE_WINDOWS } from "../constants";
import { daysBetweenDays, jakartaDay } from "../time";
import {
  adherenceOf,
  consecutiveMissed,
  dosesToday,
  indexDoseLogs,
  type Adherence,
  type DoseState,
} from "./adherence";
import { nextVisitOf, unconfirmedVisits } from "./agenda";
import { alertsFor, type PatientAlert } from "./alerts";
import type { OverviewData } from "./overview";
import { recentMissedDoses } from "./patient";
import {
  isApproved,
  type ClinicPatient,
  type ControlVisit,
  type DoseLog,
  type HealthRecord,
  type MedicationSchedule,
} from "./types";

// Daftar pasien klinik (fitur K2) dan daftar "Perlu ditindaklanjuti" (K3).
// Semuanya dihitung di browser dari data beranda; untuk jumlah pasien demo
// (puluhan) ini cukup cepat.
//
// Angka kepatuhan, dosis terlewat, dan jadwal kontrol dihitung dengan fungsi
// yang sama dengan halaman detail pasien (K4), jadi daftar dan detail selalu
// menunjukkan angka yang sama. Semua tanggal memakai kalender WIB.

/** Catatan kesehatan yang dipakai daftar: 7 hari terakhir, sama dengan detail pasien. */
const RECENT_RECORD_DAYS = 7;

/** Satu baris tabel pasien. */
export interface PatientRow {
  patient: ClinicPatient;
  approved: boolean;
  /** null untuk pasien yang belum menyetujui: datanya belum boleh dilihat. */
  adherence: Adherence | null;
  /** Jumlah dosis hari ini menurut jadwal. */
  dosesToday: number;
  /** Dosis hari ini yang tidak dijawab sampai 1 jam setelah jamnya. */
  missedToday: number;
  /** Tensi terakhir dalam 7 hari. */
  lastTensi?: HealthRecord;
  /** Jadwal kontrol terdekat yang belum selesai, mulai hari ini. */
  nextVisit?: ControlVisit;
  /** Peringatan K3, yang paling mendesak lebih dulu. */
  alerts: PatientAlert[];
  /** Bobot peringatan tertinggi, 0 jika tidak ada. */
  urgency: number;
}

function groupBy<T>(items: T[], keyOf: (item: T) => string): Map<string, T[]> {
  const groups = new Map<string, T[]>();
  for (const item of items) {
    const key = keyOf(item);
    const group = groups.get(key);
    if (group) group.push(item);
    else groups.set(key, [item]);
  }
  return groups;
}

/** Baris untuk semua pasien klinik pada waktu [now]. Urutannya sama dengan data.patients. */
export function buildPatientRows(data: OverviewData, now: Date): PatientRow[] {
  const today = jakartaDay(now);
  const schedules = groupBy<MedicationSchedule>(data.schedules, (s) => s.patientId);
  const logs = groupBy<DoseLog>(data.doseLogs, (log) => log.patientId);
  const records = groupBy<HealthRecord>(data.records, (r) => r.patientId);
  const visits = groupBy<ControlVisit>(data.visits, (v) => v.patientId);

  return data.patients.map((patient): PatientRow => {
    if (!isApproved(patient)) {
      return { patient, approved: false, adherence: null, dosesToday: 0, missedToday: 0, alerts: [], urgency: 0 };
    }

    const patientSchedules = schedules.get(patient.id) ?? [];
    const logsByKey = indexDoseLogs(logs.get(patient.id) ?? []);
    const doses = dosesToday(patientSchedules, logsByKey, now);
    const missedToday = doses.filter((dose) => dose.status === "terlewat");
    const adherence = adherenceOf(patientSchedules, logsByKey, ADHERENCE_WINDOWS.week, now);
    const patientVisits = visits.get(patient.id) ?? [];
    // Terbaru lebih dulu (urutan data beranda), hanya 7 hari terakhir.
    const recentRecords = (records.get(patient.id) ?? []).filter(
      (record) => daysBetweenDays(jakartaDay(record.time), today) < RECENT_RECORD_DAYS,
    );
    let lastMissed: DoseState | undefined;
    for (const dose of recentMissedDoses(patientSchedules, logsByKey, now)) {
      if (!lastMissed || dose.occurrence.dueAt > lastMissed.occurrence.dueAt) lastMissed = dose;
    }

    const alerts = alertsFor({
      now,
      adherence,
      missedToday,
      consecutiveMissed: consecutiveMissed(patientSchedules, logsByKey, now),
      lastMissed,
      records: recentRecords,
      unconfirmedVisits: unconfirmedVisits(patientVisits, now),
    });

    return {
      patient,
      approved: true,
      adherence,
      dosesToday: doses.length,
      missedToday: missedToday.length,
      lastTensi: recentRecords.find((record) => record.type === "tensi"),
      nextVisit: nextVisitOf(patientVisits, now) ?? undefined,
      alerts,
      urgency: alerts[0]?.weight ?? 0,
    };
  });
}

// ---------------------------------------------------------------------------
// Perlu ditindaklanjuti (K3)
// ---------------------------------------------------------------------------

const totalWeight = (row: PatientRow) => row.alerts.reduce((sum, item) => sum + item.weight, 0);

const byName = (a: PatientRow, b: PatientRow) =>
  a.patient.name.toLowerCase().localeCompare(b.patient.name.toLowerCase());

/** Paling mendesak lebih dulu: peringatan terberat, lalu jumlah bobot, lalu nama. */
export function compareUrgency(a: PatientRow, b: PatientRow): number {
  return b.urgency - a.urgency || totalWeight(b) - totalWeight(a) || byName(a, b);
}

/** Pasien yang memicu peringatan, paling mendesak lebih dulu. */
export function followUpRows(rows: PatientRow[]): PatientRow[] {
  return rows.filter((row) => row.alerts.length > 0).sort(compareUrgency);
}

// ---------------------------------------------------------------------------
// Cari, filter, dan urutkan (K2)
// ---------------------------------------------------------------------------

export type PatientFilter = "semua" | "peringatan" | "menunggu";

export const PATIENT_FILTERS: { value: PatientFilter; label: string }[] = [
  { value: "semua", label: "Semua" },
  { value: "peringatan", label: "Perlu ditindaklanjuti" },
  { value: "menunggu", label: "Menunggu persetujuan" },
];

export function isPatientFilter(value: string | null): value is PatientFilter {
  return PATIENT_FILTERS.some((filter) => filter.value === value);
}

export function matchesFilter(row: PatientRow, filter: PatientFilter): boolean {
  switch (filter) {
    case "semua":
      return true;
    case "peringatan":
      return row.alerts.length > 0;
    case "menunggu":
      return !row.approved;
  }
}

/** Cocok jika nama atau email mengandung semua kata yang dicari. */
export function matchesQuery(row: PatientRow, query: string): boolean {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const haystack = `${row.patient.name} ${row.patient.email}`.toLowerCase();
  return words.every((word) => haystack.includes(word));
}

export type SortKey = "peringatan" | "nama" | "kepatuhan" | "terlewat" | "tensi" | "kontrol";
export type SortDirection = "naik" | "turun";

export const SORT_OPTIONS: { value: SortKey; label: string; direction: SortDirection }[] = [
  { value: "peringatan", label: "Paling mendesak", direction: "turun" },
  { value: "nama", label: "Nama A–Z", direction: "naik" },
  { value: "kepatuhan", label: "Kepatuhan terendah", direction: "naik" },
  { value: "terlewat", label: "Dosis terlewat terbanyak", direction: "turun" },
  { value: "tensi", label: "Tensi tertinggi", direction: "turun" },
  { value: "kontrol", label: "Kontrol terdekat", direction: "naik" },
];

export const DEFAULT_SORT: SortKey = "peringatan";

export function isSortKey(value: string | null): value is SortKey {
  return SORT_OPTIONS.some((option) => option.value === value);
}

export function defaultDirection(key: SortKey): SortDirection {
  return SORT_OPTIONS.find((option) => option.value === key)?.direction ?? "naik";
}

/** Nilai yang diurutkan. null (data belum ada) selalu di bawah, ke arah mana pun. */
function sortValue(row: PatientRow, key: SortKey): number | string | null {
  switch (key) {
    case "peringatan":
      return row.approved ? row.urgency * 1000 + totalWeight(row) : null;
    case "nama":
      return row.patient.name.toLowerCase();
    case "kepatuhan":
      return row.adherence?.percent ?? null;
    case "terlewat":
      return row.approved ? row.missedToday : null;
    case "tensi":
      return row.lastTensi?.systolic ?? null;
    case "kontrol":
      return row.nextVisit?.date.getTime() ?? null;
  }
}

export function sortRows(rows: PatientRow[], key: SortKey, direction: SortDirection): PatientRow[] {
  const sign = direction === "naik" ? 1 : -1;
  return [...rows].sort((a, b) => {
    const x = sortValue(a, key);
    const y = sortValue(b, key);
    if (x === null || y === null) {
      if (x !== y) return x === null ? 1 : -1;
    } else if (x !== y) {
      const order = typeof x === "string" && typeof y === "string" ? x.localeCompare(y) : Number(x) - Number(y);
      if (order !== 0) return order * sign;
    }
    // Sama: pasien yang sudah menyetujui dulu, lalu menurut nama.
    if (a.approved !== b.approved) return a.approved ? -1 : 1;
    return byName(a, b);
  });
}
