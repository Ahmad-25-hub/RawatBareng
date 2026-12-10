import "server-only";
import { io } from "next/cache";
import { redirect } from "next/navigation";
import { createAccountRemote } from "../clinic/remote";
import type { AppUser, Clinic } from "../clinic/types";
import { hasSupabaseConfig } from "../config";
import { createServerSupabase } from "../supabase/server";
import { openClinicAccount, type ClinicAccess } from "./clinic-access";
import { configMessage } from "./messages";

/**
 * Akun petugas yang sedang membuka dashboard, beserta kliniknya.
 *
 * - Belum masuk: diarahkan ke /masuk.
 * - Bukan akun klinik, atau belum punya klinik: dikeluarkan lewat /keluar.
 * - Gagal memuat (misalnya jaringan): sesi dibiarkan, dashboard menampilkan
 *   pesan dan tombol coba lagi.
 */
export async function getClinicAccess(): Promise<ClinicAccess> {
  if (!hasSupabaseConfig) redirect("/masuk");

  // Akun selalu diperiksa saat permintaan sungguhan, tidak pernah dipra-render.
  // Supabase membaca jam (Date.now()) untuk mengecek masa berlaku sesi; tanpa
  // io(), Partial Prefetching bisa menjalankannya saat pra-render memakai
  // cookie asli, dan Next.js menolaknya.
  await io();

  const supabase = await createServerSupabase();
  const { data } = await supabase.auth.getClaims();
  const userId = data?.claims?.sub;
  if (!userId) redirect("/masuk");

  const access = await openClinicAccount(createAccountRemote(supabase), userId);
  if (access.ok || access.reason === "gagal-memuat") return access;
  redirect(`/keluar?alasan=${access.reason}`);
}

export type ClinicSession = { ok: true; user: AppUser; clinic: Clinic } | { ok: false; message: string };

/**
 * Sama seperti [getClinicAccess], tetapi tidak mengalihkan halaman.
 * Dipakai Server Action (formulir jadwal kontrol) supaya kesalahan bisa
 * dikembalikan sebagai pesan di formulir.
 */
export async function getClinicSession(): Promise<ClinicSession> {
  if (!hasSupabaseConfig) return { ok: false, message: configMessage };

  const supabase = await createServerSupabase();
  const { data } = await supabase.auth.getClaims();
  const userId = data?.claims?.sub;
  if (!userId) return { ok: false, message: "Sesi sudah berakhir. Masuk lagi untuk melanjutkan." };

  const access = await openClinicAccount(createAccountRemote(supabase), userId);
  return access.ok ? access : { ok: false, message: access.message };
}
