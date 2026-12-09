import { Suspense, type ReactNode } from "react";
import { ClinicShell } from "@/components/shell/clinic-shell";
import { AccessError, ShellSkeleton } from "@/components/shell/shell-states";
import { getClinicAccess } from "@/lib/auth/session";

/**
 * Semua halaman dashboard. Akun diperiksa di server setiap kali dibuka:
 * hanya petugas klinik yang sampai ke kerangka dashboard.
 */
export default function DashboardLayout({ children }: { children: ReactNode }) {
  return (
    <Suspense fallback={<ShellSkeleton />}>
      <Gate>{children}</Gate>
    </Suspense>
  );
}

async function Gate({ children }: { children: ReactNode }) {
  const access = await getClinicAccess();
  if (!access.ok) return <AccessError message={access.message} />;
  return (
    <ClinicShell user={access.user} clinic={access.clinic}>
      {children}
    </ClinicShell>
  );
}
