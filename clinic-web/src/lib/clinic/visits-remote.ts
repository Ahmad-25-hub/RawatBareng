import type { SupabaseClient } from "@supabase/supabase-js";
import { watchTables } from "./realtime";
import { rows, withTimeout } from "./remote";
import { visitFromRow, type ControlVisit } from "./types";

type Row = Record<string, unknown>;

/** Jadwal kontrol semua pasien klinik dalam satu rentang waktu. */
export interface VisitsRemote {
  fetchRange(from: Date, to: Date): Promise<ControlVisit[]>;
  /**
   * Memanggil [onChange] setiap jadwal kontrol berubah, termasuk yang dibuat
   * pasien dari HP, atau saat pasien menyetujui atau memutus klinik (K7).
   * Mengembalikan fungsi untuk berhenti mendengarkan.
   */
  watch(clinicId: string, onChange: () => void): () => void;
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

    watch(clinicId, onChange) {
      return watchTables(
        getDb(),
        "agenda-kontrol",
        [{ table: "control_visits" }, { table: "clinic_patients", filter: `clinic_id=eq.${clinicId}` }],
        onChange,
      );
    },
  };
}
