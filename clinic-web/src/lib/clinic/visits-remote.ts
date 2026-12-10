import type { SupabaseClient } from "@supabase/supabase-js";
import { rows, withTimeout } from "./remote";
import { visitFromRow, type ControlVisit } from "./types";

type Row = Record<string, unknown>;

/** Jadwal kontrol semua pasien klinik dalam satu rentang waktu. */
export interface VisitsRemote {
  fetchRange(from: Date, to: Date): Promise<ControlVisit[]>;
}

export function createVisitsRemote(getDb: () => SupabaseClient): VisitsRemote {
  return {
    async fetchRange(from, to) {
      const data = await rows<Row[]>(
        withTimeout(
          getDb()
            .from("control_visits")
            .select("*, clinics(name)")
            .gte("visit_at", from.toISOString())
            .lt("visit_at", to.toISOString())
            .order("visit_at"),
        ),
      );
      return data.map(visitFromRow);
    },
  };
}
