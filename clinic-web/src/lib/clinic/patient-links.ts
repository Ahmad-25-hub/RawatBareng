import { offlineMessage } from "../auth/messages";
import type { PatientLinkRemote } from "./remote";

// Tambah dan lepas pasien (fitur K6). Alurnya sama dengan penautan keluarga:
// petugas memasukkan kode undangan 6 huruf dari aplikasi pasien, statusnya
// "menunggu" sampai pasien menyetujui dari HP. Aturan sebenarnya (kode
// benar, belum terdaftar, hanya petugas klinik itu) diperiksa di database.

export const INVITE_CODE_LENGTH = 6;

export const emptyCodeMessage = "Masukkan kode undangan dari aplikasi pasien.";
export const invalidCodeMessage = `Kode undangan terdiri dari ${INVITE_CODE_LENGTH} huruf atau angka.`;

export type LinkResult = { ok: true } | { ok: false; message: string };

/** Huruf besar, tanpa spasi atau tanda hubung: " siti-24 " → "SITI24". */
export function normalizeInviteCode(text: string): string {
  return text.replace(/[\s-]/g, "").toUpperCase();
}

/** Pemeriksaan sebelum bertanya ke server. null berarti kodenya bisa dikirim. */
export function validateInviteCode(code: string): string | null {
  if (code === "") return emptyCodeMessage;
  if (!new RegExp(`^[A-Z0-9]{${INVITE_CODE_LENGTH}}$`).test(code)) return invalidCodeMessage;
  return null;
}

/**
 * Pesan untuk petugas. Kesalahan dari RPC (`raise exception`, kode P0001)
 * sudah berbahasa Indonesia; kesalahan database lain ditampilkan apa adanya;
 * sisanya (jaringan, waktu tunggu habis) dianggap tidak ada internet.
 */
export function linkErrorMessage(error: unknown): string {
  if (typeof error === "object" && error !== null) {
    const { code, message } = error as { code?: unknown; message?: unknown };
    if (typeof message === "string" && typeof code === "string" && code !== "") {
      return code === "P0001" ? message : `Gagal: ${message}`;
    }
  }
  return offlineMessage;
}

/** Kesalahan biasa dari RPC (misalnya kode salah) tidak perlu dicatat di konsol. */
function isExpected(error: unknown): boolean {
  return typeof error === "object" && error !== null && (error as { code?: unknown }).code === "P0001";
}

/** Petugas memasukkan kode undangan pasien. */
export async function requestPatientLink(remote: PatientLinkRemote, clinicId: string, text: string): Promise<LinkResult> {
  const code = normalizeInviteCode(text);
  const invalid = validateInviteCode(code);
  if (invalid) return { ok: false, message: invalid };
  try {
    await remote.requestLink(clinicId, code);
    return { ok: true };
  } catch (error) {
    if (!isExpected(error)) console.error("Gagal meminta tautan pasien:", error);
    return { ok: false, message: linkErrorMessage(error) };
  }
}

/** Melepas pasien, atau membatalkan permintaan yang belum disetujui. */
export async function unlinkPatient(remote: PatientLinkRemote, clinicId: string, patientId: string): Promise<LinkResult> {
  try {
    await remote.unlink(clinicId, patientId);
    return { ok: true };
  } catch (error) {
    if (!isExpected(error)) console.error("Gagal melepas pasien:", error);
    return { ok: false, message: linkErrorMessage(error) };
  }
}
