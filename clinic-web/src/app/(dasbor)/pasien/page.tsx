import type { Metadata } from "next";
import { PatientList } from "@/components/pasien/patient-list";

export const metadata: Metadata = { title: "Pasien" };

export default function Page() {
  return <PatientList />;
}
