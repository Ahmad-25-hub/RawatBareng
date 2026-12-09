import type { Metadata } from "next";
import { Suspense } from "react";
import { PatientDetail } from "@/components/patient-detail";

export const metadata: Metadata = { title: "Detail pasien" };

export default function Page({ params }: PageProps<"/pasien/[id]">) {
  return (
    <Suspense>
      <Detail params={params} />
    </Suspense>
  );
}

async function Detail({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <PatientDetail id={id} />;
}
