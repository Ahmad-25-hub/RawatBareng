import { createBrowserClient } from "@supabase/ssr";
import type { SupabaseClient } from "@supabase/supabase-js";
import { supabaseKey, supabaseUrl } from "../config";

let client: SupabaseClient | undefined;

/**
 * Klien Supabase di browser. Sesinya dibaca dari cookie yang ditulis saat
 * masuk, jadi Realtime dan query berjalan atas nama petugas klinik.
 */
export function getBrowserClient(): SupabaseClient {
  client ??= createBrowserClient(supabaseUrl, supabaseKey);
  return client;
}
