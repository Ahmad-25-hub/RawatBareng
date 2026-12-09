import "server-only";
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { supabaseKey, supabaseUrl } from "../config";

/** Klien Supabase untuk Server Component, Server Action, dan Route Handler. */
export async function createServerSupabase() {
  const cookieStore = await cookies();
  return createServerClient(supabaseUrl, supabaseKey, {
    cookies: {
      getAll: () => cookieStore.getAll(),
      setAll(cookiesToSet) {
        try {
          for (const { name, value, options } of cookiesToSet) cookieStore.set(name, value, options);
        } catch {
          // Server Component tidak boleh menulis cookie. Tidak masalah:
          // proxy.ts sudah memperbarui sesi sebelum halaman dirender.
        }
      },
    },
  });
}

/** Menghapus cookie sesi Supabase, dipakai jika keluar di server gagal. */
export async function clearAuthCookies() {
  const cookieStore = await cookies();
  for (const { name } of cookieStore.getAll()) {
    if (name.startsWith("sb-") && name.includes("-auth-token")) cookieStore.delete(name);
  }
}
