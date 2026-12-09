import { isAuthRetryableFetchError, type AuthError } from "@supabase/supabase-js";

// Pesan untuk pengguna. Kalimatnya sama dengan aplikasi HP
// (lib/services/account_service.dart) supaya terasa satu produk.

export const offlineMessage = "Tidak bisa terhubung ke server. Periksa koneksi internet.";
export const notClinicMessage =
  "Akun ini bukan akun klinik. Pasien dan keluarga masuk lewat aplikasi RawatBareng di HP.";
export const noClinicMessage =
  "Akun klinik ini belum terdaftar di klinik mana pun. Hubungi admin RawatBareng.";
export const emptyMessage = "Isi email dan kata sandi terlebih dulu.";
export const invalidEmailMessage = "Format email belum benar";
export const loadMessage = `Gagal memuat profil. ${offlineMessage}`;
export const configMessage =
  "Alamat Supabase belum diatur. Salin .env.example menjadi .env.local lalu isi alamat dan kunci publiknya.";

/** Alasan sebuah sesi ditolak. Dipakai di alamat /masuk?alasan=…. */
export type RejectReason = "bukan-klinik" | "tanpa-klinik";

const REJECT_MESSAGES: Record<RejectReason, string> = {
  "bukan-klinik": notClinicMessage,
  "tanpa-klinik": noClinicMessage,
};

export function isRejectReason(value: string | null): value is RejectReason {
  return value !== null && value in REJECT_MESSAGES;
}

export function rejectMessage(reason: string | null): string | null {
  return isRejectReason(reason) ? REJECT_MESSAGES[reason] : null;
}

export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

/** Pemeriksaan sebelum bertanya ke server. null berarti isian sudah benar. */
export function validateLogin(email: string, password: string): string | null {
  const normalized = normalizeEmail(email);
  if (!normalized || !password) return emptyMessage;
  if (!normalized.includes("@")) return invalidEmailMessage;
  return null;
}

/** Menerjemahkan kesalahan Supabase Auth ke pesan untuk pengguna. */
export function authMessage(error: AuthError): string {
  if (isAuthRetryableFetchError(error)) return offlineMessage;
  switch (error.code) {
    case "invalid_credentials":
      return "Email atau kata sandi salah";
    case "email_address_invalid":
      return invalidEmailMessage;
    case "email_not_confirmed":
      return "Email belum dikonfirmasi. Cek kotak masuk email kamu.";
    case "over_request_rate_limit":
    case "over_email_send_rate_limit":
      return "Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.";
    default:
      return `Gagal: ${error.message}`;
  }
}
