import { addDays, dateOnly, isSameDay, weekStartOf } from "../format";
import type { OverviewRemote } from "./remote";
import {
  isApproved,
  recordLevel,
  type ClinicPatient,
  type ControlVisit,
  type HealthRecord,
  type RecordType,
} from "./types";

/** Data beranda dashboard klinik. */
export interface OverviewData {
  /** Urut: yang sudah disetujui dulu, lalu menurut nama. */
  patients: ClinicPatient[];
  /** Jadwal kontrol pasien yang disetujui, dari awal pekan ini, terdekat dulu. */
  visits: ControlVisit[];
  /** Catatan kesehatan 7 hari terakhir, terbaru lebih dulu. */
  records: HealthRecord[];
}

export const EMPTY_OVERVIEW: OverviewData = { patients: [], visits: [], records: [] };

/** Memuat pasien, jadwal kontrol (±2 bulan), dan catatan 7 hari terakhir. */
export async function loadOverview(remote: OverviewRemote, clinicId: string, now: Date): Promise<OverviewData> {
  const today = dateOnly(now);
  const [patients, visits, records] = await Promise.all([
    remote.fetchPatients(clinicId),
    remote.fetchVisits(weekStartOf(today), addDays(today, 61)),
    remote.fetchRecords(addDays(today, -6)),
  ]);

  // RLS sudah menyaring di server; ini hanya penjagaan tambahan supaya
  // pasien yang belum menyetujui tidak pernah ikut dihitung.
  const approved = new Set(patients.filter(isApproved).map((p) => p.id));
  return {
    patients: [...patients].sort((a, b) => {
      if (isApproved(a) !== isApproved(b)) return isApproved(a) ? -1 : 1;
      return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
    }),
    visits: visits.filter((v) => approved.has(v.patientId)).sort((a, b) => a.date.getTime() - b.date.getTime()),
    records: records.filter((r) => approved.has(r.patientId)).sort((a, b) => b.time.getTime() - a.time.getTime()),
  };
}

export type OverviewSummary = ReturnType<typeof summarize>;

/** Angka ringkasan beranda pada waktu [now]. */
export function summarize(data: OverviewData, now: Date) {
  const today = dateOnly(now);
  const weekStart = weekStartOf(today);
  const weekEnd = addDays(weekStart, 7);
  const patientsById = new Map(data.patients.map((p) => [p.id, p]));

  /** Jadwal yang belum selesai mulai hari ini. */
  const upcomingVisits = data.visits.filter((v) => !v.done && v.date >= today);

  /** Tensi dan gula darah di luar batas (batas sama dengan aplikasi HP). */
  const readingsOutOfRange = data.records.filter((r) => {
    const level = recordLevel(r);
    return r.type !== "keluhan" && level !== null && level !== "normal";
  });

  const countOf = (type: RecordType) => data.records.filter((r) => r.type === type).length;

  return {
    /** Waktu ringkasan ini dihitung. */
    now,
    approvedPatients: data.patients.filter(isApproved),
    pendingPatients: data.patients.filter((p) => !isApproved(p)),
    /** Jadwal kontrol Senin–Minggu pekan ini, termasuk yang sudah selesai. */
    visitsThisWeek: data.visits.filter((v) => v.date >= weekStart && v.date < weekEnd),
    visitsToday: data.visits.filter((v) => isSameDay(v.date, today)),
    upcomingVisits,
    readingsOutOfRange,
    patientsOutOfRange: new Set(readingsOutOfRange.map((r) => r.patientId)).size,
    counts: { tensi: countOf("tensi"), gulaDarah: countOf("gulaDarah"), keluhan: countOf("keluhan") },
    /** Jumlah catatan per hari, dari 6 hari lalu sampai hari ini. */
    recordsPerDay: [6, 5, 4, 3, 2, 1, 0].map(
      (daysAgo) => data.records.filter((r) => isSameDay(r.time, addDays(today, -daysAgo))).length,
    ),
    patientById: (id: string) => patientsById.get(id),
    nextVisitOf: (patientId: string) => upcomingVisits.find((v) => v.patientId === patientId),
    latestOf: (patientId: string, type: RecordType) =>
      data.records.find((r) => r.patientId === patientId && r.type === type),
  };
}
