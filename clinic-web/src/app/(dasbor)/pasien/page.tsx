import type { Metadata } from "next";
import { Suspense } from "react";
import { PatientsPage } from "@/components/patients/patients-page";

export const metadata: Metadata = { title: "Pasien" };

/** Daftar pasien (K2) serta tambah dan lepas pasien (K6). */
export default function Page() {
  // PatientsPage membaca filter dari alamat (useSearchParams), jadi perlu Suspense.
  return (
    <Suspense>
      <PatientsPage />
    </Suspense>
  );
}
