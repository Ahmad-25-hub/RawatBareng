import type { SupabaseClient } from "@supabase/supabase-js";
import { RECORD_WINDOW_DAYS } from "../constants";
import type { PatientDetail } from "./patient";
import { watchTables } from "./realtime";
import { rows, withTimeout } from "./remote";
import {
  doseLogFromRow,
  patientFromRows,
  recordFromRow,
  scheduleFromRow,
  visitFromRow,
  type ControlVisit,
  type DoseLog,
  type HealthRecord,
  type MedicationSchedule,
} from "./types";

/**
 * Data satu pasien untuk halaman detail (K4).
 *
 * Semua query berjalan dengan sesi petugas klinik, jadi RLS database yang
 * menentukan data mana yang boleh dibaca. Pasien yang tidak tertaut ke klinik
 * ini tidak dikembalikan sama sekali (bukan sekadar disamarkan).
 */
export interface PatientRemote {
  /** null berarti pasien tidak tertaut ke klinik ini atau belum disetujui. */
  fetchDetail(patientId: string, clinicId: string, now: Date): Promise<PatientDetail | null>;
  /**
   * Memanggil [onChange] setiap data pasien ini berubah, misalnya pasien
   * mencatat dari HP atau memutus tautan klinik (K7). Mengembalikan fungsi
   * untuk berhenti mendengarkan.
   */
  watch(clinicId: string, patientId: string, onChange: () => void): () => void;
}

type Row = Record<string, unknown>;

/** Jawaban pasien terlalu tua tidak dipakai; 40 hari cukup untuk jendela 30 hari. */
const DOSE_LOG_WINDOW_DAYS = RECORD_WINDOW_DAYS + 10;

function daysAgo(now: Date, days: number): string {
  return new Date(now.getTime() - days * 86_400_000).toISOString();
}

export function createPatientRemote(getDb: () => SupabaseClient): PatientRemote {
  return {
    async fetchDetail(patientId, clinicId, now) {
      const db = getDb();

      const links = await rows<Row[]>(
        withTimeout(
          db
            .from("clinic_patients")
            .select("patient_id, status, created_at, approved_at")
            .eq("clinic_id", clinicId)
            .eq("patient_id", patientId)
            .limit(1),
        ),
      );
      if (links.length === 0) return null;

      const [profiles, schedules, logs, records, visits] = await Promise.all([
        rows<Row[]>(withTimeout(db.from("profiles").select("id, name, email").eq("id", patientId).limit(1))),
        rows<Row[]>(
          withTimeout(
            db
              .from("medication_schedules")
              .select(
                "id, patient_id, medicine_id, medicine_name, strength, dose_amount, dose_unit, times, start_date, end_date, instruction, note",
              )
              .eq("patient_id", patientId)
              .order("medicine_name"),
          ),
        ),
        rows<Row[]>(
          withTimeout(
            db
              .from("dose_logs")
              .select("patient_id, dose_key, status, answered_at")
              .eq("patient_id", patientId)
              .gte("answered_at", daysAgo(now, DOSE_LOG_WINDOW_DAYS))
              .order("answered_at", { ascending: false })
              .limit(2000),
          ),
        ),
        rows<Row[]>(
          withTimeout(
            db
              .from("health_records")
              .select("*")
              .eq("patient_id", patientId)
              .gte("recorded_at", daysAgo(now, RECORD_WINDOW_DAYS + 1))
              .order("recorded_at", { ascending: false })
              .limit(500),
          ),
        ),
        rows<Row[]>(
          withTimeout(
            db
              .from("control_visits")
              .select("*, clinics(name)")
              .eq("patient_id", patientId)
              .order("visit_at", { ascending: false })
              .limit(200),
          ),
        ),
      ]);

      return {
        patient: patientFromRows(links[0], profiles[0]),
        schedules: schedules.map<MedicationSchedule>(scheduleFromRow),
        doseLogs: logs.map<DoseLog>(doseLogFromRow),
        records: records.map<HealthRecord>(recordFromRow),
        visits: visits.map<ControlVisit>(visitFromRow),
      };
    },

    watch(clinicId, patientId, onChange) {
      const ofPatient = `patient_id=eq.${patientId}`;
      return watchTables(
        getDb(),
        "detail-pasien",
        [
          { table: "clinic_patients", filter: `clinic_id=eq.${clinicId}` },
          { table: "medication_schedules", filter: ofPatient },
          { table: "dose_logs", filter: ofPatient },
          { table: "health_records", filter: ofPatient },
          { table: "control_visits", filter: ofPatient },
        ],
        onChange,
      );
    },
  };
}
