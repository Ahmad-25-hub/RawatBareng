"use server";

import type { SupabaseClient } from "@supabase/supabase-js";
import { openClinicAccount } from "@/lib/auth/clinic-access";
import { configMessage } from "@/lib/auth/messages";
import {
  hasErrors,
  validateVisitForm,
  type VisitFormErrors,
  type VisitFormInput,
} from "@/lib/clinic/agenda";
import { createAccountRemote } from "@/lib/clinic/remote";
import type { Clinic } from "@/lib/clinic/types";
import {
  approvedPatientIds,
  deleteControlVisit,
  insertControlVisit,
  updateControlVisit,
  visitRecordOf,
  VisitWriteError,
  type VisitWriteInput,
} from "@/lib/clinic/visits-write";
import { hasSupabaseConfig } from "@/lib/config";
import { createServerSupabase } from "@/lib/supabase/server";

// Aksi formulir jadwal kontrol (K5). Seluruh penulisan berjalan di server:
// clinic_id diambil dari sesi petugas, bukan dari isian formulir.

export type VisitActionResult =
  | { ok: true; message: string }
  | { ok: false; message: string; errors?: VisitFormErrors };

const SESSION_ENDED = "Sesi sudah berakhir. Masuk lagi untuk melanjutkan.";
const SAVE_FAILED = "Jadwal belum bisa disimpan. Periksa koneksi internet lalu coba lagi.";
const DELETE_FAILED = "Jadwal belum bisa dihapus. Periksa koneksi internet lalu coba lagi.";

interface ClinicContext {
  db: SupabaseClient;
  clinic: Clinic;
}

async function clinicContext(): Promise<ClinicContext | { error: string }> {
  if (!hasSupabaseConfig) return { error: configMessage };

  const db = await createServerSupabase();
  const { data } = await db.auth.getClaims();
  const userId = data?.claims?.sub;
  if (!userId) return { error: SESSION_ENDED };

  const access = await openClinicAccount(createAccountRemote(db), userId);
  if (!access.ok) return { error: access.message };
  return { db, clinic: access.clinic };
}

function text(value: unknown): string {
  return typeof value === "string" ? value : "";
}

/** Isian datang dari browser, jadi dibersihkan dulu sebelum divalidasi. */
function normalize(input: VisitFormInput): VisitFormInput {
  return {
    patientId: text(input?.patientId).trim(),
    date: text(input?.date).trim(),
    time: text(input?.time).trim(),
    place: text(input?.place),
    doctor: text(input?.doctor),
    note: text(input?.note),
    done: input?.done === true,
  };
}

function visitIdOf(value: unknown): string {
  const id = text(value).trim();
  return id.length > 0 && id.length <= 120 ? id : "";
}

interface Checked {
  errors: VisitFormErrors;
  record: VisitWriteInput | null;
}

async function check(context: ClinicContext, form: VisitFormInput, editing: boolean): Promise<Checked> {
  const approved = await approvedPatientIds(context.db, context.clinic.id);
  const errors = validateVisitForm(form, { approvedPatientIds: approved, now: new Date(), editing });
  return { errors, record: hasErrors(errors) ? null : visitRecordOf(form) };
}

export async function createControlVisit(input: VisitFormInput): Promise<VisitActionResult> {
  const context = await clinicContext();
  if ("error" in context) return { ok: false, message: context.error };

  try {
    const { errors, record } = await check(context, normalize(input), false);
    if (!record) return { ok: false, message: "Periksa kembali isian jadwal.", errors };

    await insertControlVisit(context.db, context.clinic.id, record);
    return { ok: true, message: "Jadwal kontrol tersimpan dan langsung terlihat di HP pasien." };
  } catch (error) {
    console.error("Gagal membuat jadwal kontrol:", error);
    return {
      ok: false,
      message: error instanceof VisitWriteError ? error.message : SAVE_FAILED,
    };
  }
}

export async function updateControlVisitAction(
  id: string,
  input: VisitFormInput,
): Promise<VisitActionResult> {
  const context = await clinicContext();
  if ("error" in context) return { ok: false, message: context.error };

  const visitId = visitIdOf(id);
  if (!visitId) return { ok: false, message: "Jadwal yang ingin diubah tidak dikenal." };

  try {
    const { errors, record } = await check(context, normalize(input), true);
    if (!record) return { ok: false, message: "Periksa kembali isian jadwal.", errors };

    await updateControlVisit(context.db, context.clinic.id, visitId, record);
    return { ok: true, message: "Perubahan jadwal kontrol tersimpan." };
  } catch (error) {
    console.error("Gagal mengubah jadwal kontrol:", error);
    return {
      ok: false,
      message: error instanceof VisitWriteError ? error.message : SAVE_FAILED,
    };
  }
}

export async function deleteControlVisitAction(id: string): Promise<VisitActionResult> {
  const context = await clinicContext();
  if ("error" in context) return { ok: false, message: context.error };

  const visitId = visitIdOf(id);
  if (!visitId) return { ok: false, message: "Jadwal yang ingin dihapus tidak dikenal." };

  try {
    await deleteControlVisit(context.db, context.clinic.id, visitId);
    return { ok: true, message: "Jadwal kontrol dihapus." };
  } catch (error) {
    console.error("Gagal menghapus jadwal kontrol:", error);
    return {
      ok: false,
      message: error instanceof VisitWriteError ? error.message : DELETE_FAILED,
    };
  }
}
