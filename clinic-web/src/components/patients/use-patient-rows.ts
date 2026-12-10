import { useMemo } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import { buildPatientRows, type PatientRow } from "@/lib/clinic/patient-list";

/**
 * Baris daftar pasien (K2) beserta peringatannya (K3), dihitung ulang setiap
 * data berubah (Realtime) dan setiap menit. null selama jam belum diketahui
 * (saat dirender di server).
 */
export function usePatientRows(): PatientRow[] | null {
  const { overview, now } = useClinic();
  return useMemo(() => (now ? buildPatientRows(overview.data, now) : null), [overview.data, now]);
}
