import type { SupabaseClient } from "@supabase/supabase-js";

/** Satu tabel yang didengarkan. `filter` memakai format Supabase, misalnya `patient_id=eq.<id>`. */
export interface WatchedTable {
  table: string;
  filter?: string;
}

/** Bagian kecil klien Supabase yang dipakai di sini, supaya bisa diuji tanpa server. */
export type RealtimeDb = Pick<SupabaseClient, "channel" | "removeChannel">;

let sequence = 0;

/**
 * Mendengarkan perubahan beberapa tabel lewat satu channel Realtime, untuk
 * pembaruan langsung di dashboard (K7). Mengembalikan fungsi untuk berhenti.
 *
 * Isi perubahan tidak dipakai: `onChange` cukup memberi tanda agar data dimuat
 * ulang lewat query biasa, sehingga RLS tetap menentukan apa yang terlihat.
 *
 * Supabase tidak bisa memfilter event DELETE. Untuk tabel yang difilter,
 * INSERT dan UPDATE memakai filter, sedangkan DELETE didengarkan tanpa filter
 * agar catatan yang dihapus atau tautan yang diputus dari HP tetap terlihat.
 * Event DELETE hanya membawa primary key, dan pemuatan ulang yang tidak perlu
 * sudah diredam oleh jeda di store.
 */
export function watchTables(
  db: RealtimeDb,
  name: string,
  tables: WatchedTable[],
  onChange: () => void,
): () => void {
  sequence += 1;
  let channel = db.channel(`${name}-${sequence}`);
  for (const { table, filter } of tables) {
    if (!filter) {
      channel = channel.on("postgres_changes", { event: "*", schema: "public", table }, onChange);
      continue;
    }
    channel = channel
      .on("postgres_changes", { event: "INSERT", schema: "public", table, filter }, onChange)
      .on("postgres_changes", { event: "UPDATE", schema: "public", table, filter }, onChange)
      .on("postgres_changes", { event: "DELETE", schema: "public", table }, onChange);
  }
  channel.subscribe();
  return () => {
    void db.removeChannel(channel);
  };
}
