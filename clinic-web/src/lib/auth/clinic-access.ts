import { isAuthError } from "@supabase/supabase-js";
import type { AccountRemote } from "../clinic/remote";
import type { AppUser, Clinic } from "../clinic/types";
import {
  authMessage,
  loadMessage,
  noClinicMessage,
  normalizeEmail,
  notClinicMessage,
  offlineMessage,
  validateLogin,
  type RejectReason,
} from "./messages";

// Login petugas klinik (fitur K1).
//
// Hanya akun berperan `klinik` yang sudah didaftarkan admin ke sebuah klinik
// yang bisa masuk. Akun pasien dan keluarga langsung dikeluarkan lagi dan
// diarahkan ke aplikasi HP. Pemeriksaan ini untuk kenyamanan pengguna; batas
// data yang sebenarnya tetap dijaga RLS di database.

export type ClinicAccess =
  | { ok: true; user: AppUser; clinic: Clinic }
  | { ok: false; reason: RejectReason | "gagal-memuat"; message: string };

/**
 * Memeriksa peran dan klinik sebuah akun yang sudah masuk. Tidak
 * mengeluarkan akun: itu keputusan pemanggil.
 */
export async function openClinicAccount(remote: AccountRemote, userId: string): Promise<ClinicAccess> {
  try {
    const user = await remote.fetchProfile(userId);
    if (user.role !== "klinik") return { ok: false, reason: "bukan-klinik", message: notClinicMessage };
    const clinic = await remote.fetchClinicOf(userId);
    if (!clinic) return { ok: false, reason: "tanpa-klinik", message: noClinicMessage };
    return { ok: true, user, clinic };
  } catch (error) {
    console.error("Gagal memuat akun klinik:", error);
    return { ok: false, reason: "gagal-memuat", message: loadMessage };
  }
}

export type SignInResult = { ok: true; user: AppUser; clinic: Clinic } | { ok: false; message: string };

/** Masuk dengan email dan kata sandi, lalu memastikan akunnya akun klinik. */
export async function signInClinic(remote: AccountRemote, email: string, password: string): Promise<SignInResult> {
  const invalid = validateLogin(email, password);
  if (invalid) return { ok: false, message: invalid };

  let userId: string;
  try {
    userId = await remote.signIn(normalizeEmail(email), password);
  } catch (error) {
    if (isAuthError(error)) return { ok: false, message: authMessage(error) };
    console.error("Gagal masuk:", error);
    return { ok: false, message: offlineMessage };
  }

  const access = await openClinicAccount(remote, userId);
  if (access.ok) return access;

  // Akun yang tidak berhak, atau yang profilnya gagal dimuat, tidak boleh
  // tertinggal dalam keadaan masuk.
  try {
    await remote.signOut();
  } catch (error) {
    console.error("Gagal keluar di server:", error);
  }
  return { ok: false, message: access.message };
}
