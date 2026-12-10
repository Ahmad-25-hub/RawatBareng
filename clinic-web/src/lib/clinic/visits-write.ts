import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { visitInstantOf, type VisitFormInput } from "./agenda";

// Penulisan jadwal kontrol (K5). clinic_id SELALU diisi dari sesi petugas di
// server, tidak pernah dari isian pengguna. RLS database juga memaksa hal yang
// sama (`control_visits` insert/update/delete butuh is_clinic_member).

export interface VisitWriteInput {
  patientId: string;
  visitAt: Date;
  place: string;
  doctor: string;
  note: string;
  done: boolean;
}

/** Kesalahan yang pesannya aman ditampilkan ke petugas. */
export class VisitWriteError extends Error {}

/** Isian formulir menjadi baris database; null jika tanggal/jam tidak valid. */
export function visitRecordOf(input: VisitFormInput): VisitWriteInput | null {
  const visitAt = visitInstantOf(input);
  if (!visitAt) return null;
  return {
    patientId: input.patientId,
    visitAt,
    place: input.place.trim(),
    doctor: input.doctor.trim(),
    note: input.note.trim(),
    done: input.done,
  };
}

function columnsOf(record: VisitWriteInput) {
  return {
    patient_id: record.patientId,
    visit_at: record.visitAt.toISOString(),
    place: record.place,
    doctor: record.doctor,
    note: record.note,
    done: record.done,
  };
}

export async function insertControlVisit(
  db: SupabaseClient,
  clinicId: string,
  record: VisitWriteInput,
): Promise<void> {
  const { error } = await db
    .from("control_visits")
    .insert({ ...columnsOf(record), clinic_id: clinicId });
  if (error) throw error;
}

export async function updateControlVisit(
  db: SupabaseClient,
  clinicId: string,
  visitId: string,
  record: VisitWriteInput,
): Promise<void> {
  const { data, error } = await db
    .from("control_visits")
    .update(columnsOf(record))
    .eq("id", visitId)
    .eq("clinic_id", clinicId)
    .select("id");
  if (error) throw error;
  if (!data || data.length === 0) {
    throw new VisitWriteError("Jadwal tidak ditemukan atau bukan milik klinik ini.");
  }
}

export async function deleteControlVisit(
  db: SupabaseClient,
  clinicId: string,
  visitId: string,
): Promise<void> {
  const { data, error } = await db
    .from("control_visits")
    .delete()
    .eq("id", visitId)
    .eq("clinic_id", clinicId)
    .select("id");
  if (error) throw error;
  if (!data || data.length === 0) {
    throw new VisitWriteError("Jadwal tidak ditemukan atau bukan milik klinik ini.");
  }
}

/** Pasien klinik yang sudah menyetujui tautan. */
export async function approvedPatientIds(db: SupabaseClient, clinicId: string): Promise<Set<string>> {
  const { data, error } = await db
    .from("clinic_patients")
    .select("patient_id")
    .eq("clinic_id", clinicId)
    .eq("status", "disetujui");
  if (error) throw error;
  return new Set((data ?? []).map((row) => String(row.patient_id)));
}
