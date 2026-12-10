import type { Metadata } from "next";
import { Suspense } from "react";
import { Card, PageContainer, PageHeader, Skeleton } from "@/components/ui";
import { JadwalKontrolPage } from "./jadwal-kontrol-page";

export const metadata: Metadata = { title: "Jadwal kontrol" };

export default function Page() {
  return (
    <Suspense fallback={<PageSkeleton />}>
      <JadwalKontrolPage />
    </Suspense>
  );
}

function PageSkeleton() {
  return (
    <PageContainer>
      <PageHeader title="Jadwal kontrol" description="Agenda semua pasien klinik per pekan." />
      <div className="mt-6 grid gap-5 @min-[1100px]:grid-cols-[minmax(0,1fr)_390px]">
        <div className="space-y-4" aria-busy aria-label="Memuat jadwal kontrol">
          <Skeleton className="h-14 w-full rounded-2xl" />
          {[0, 1, 2].map((i) => (
            <Card key={i} className="p-4">
              <Skeleton className="h-3.5 w-40" />
              <Skeleton className="mt-4 h-3 w-2/3" />
            </Card>
          ))}
        </div>
        <Skeleton className="h-[420px] w-full rounded-2xl" />
      </div>
    </PageContainer>
  );
}
