"use server";

import { redirect } from "next/navigation";
import { signInClinic } from "@/lib/auth/clinic-access";
import { configMessage } from "@/lib/auth/messages";
import { createAccountRemote } from "@/lib/clinic/remote";
import { hasSupabaseConfig } from "@/lib/config";
import { createServerSupabase } from "@/lib/supabase/server";

export type LoginState = {
  error: string | null;
  /** Bertambah setiap kali formulir dikirim. */
  attempt: number;
};

/**
 * Masuk dengan email dan kata sandi (fitur K1). Berjalan di server, jadi
 * pemeriksaan peran klinik tidak bisa dilewati dari browser.
 */
export async function login(previous: LoginState, formData: FormData): Promise<LoginState> {
  const attempt = previous.attempt + 1;
  if (!hasSupabaseConfig) return { error: configMessage, attempt };

  const email = formData.get("email");
  const password = formData.get("password");
  const supabase = await createServerSupabase();
  const result = await signInClinic(
    createAccountRemote(supabase),
    typeof email === "string" ? email : "",
    typeof password === "string" ? password : "",
  );
  if (!result.ok) return { error: result.message, attempt };

  redirect("/");
}
