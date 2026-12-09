"use client";

import { usePathname } from "next/navigation";
import { Bell, ChevronRight, Menu, RotateCw } from "lucide-react";
import { Fragment } from "react";
import { cn, iconButtonClass, PulseDot, type Tone } from "@/components/ui";
import { formatTime } from "@/lib/format";
import { useClinic, useToast } from "./clinic-provider";
import { isActive, NAV_PAGES, patientIdFrom } from "./nav";

/** Baris atas: tombol menu (layar HP), jejak halaman, status data. */
export function TopBar({ onMenu }: { onMenu: () => void }) {
  const { clinic, overview, refresh } = useClinic();
  const toast = useToast();
  const pathname = usePathname();

  const page = NAV_PAGES.find((p) => isActive(p, pathname));
  const patientId = patientIdFrom(pathname);
  const trail = [clinic.name, page?.label ?? "Dashboard"];
  if (patientId) {
    trail.push(overview.data.patients.find((p) => p.id === patientId)?.name ?? "Detail pasien");
  }

  return (
    <header className="flex h-[60px] shrink-0 items-center gap-1 border-b border-line pr-3 pl-2 rail:pl-6">
      <button type="button" onClick={onMenu} aria-label="Buka menu" className={iconButtonClass("mr-1 rail:hidden")}>
        <Menu className="size-[22px]" />
      </button>

      <nav aria-label="Jejak halaman" className="min-w-0 flex-1">
        <ol className="flex min-w-0 items-center">
          {trail.map((item, i) => {
            const last = i === trail.length - 1;
            return (
              <Fragment key={i}>
                {i > 0 && <ChevronRight aria-hidden className="mx-1.5 size-4 shrink-0 text-faint max-sm:hidden" />}
                <li
                  aria-current={last ? "page" : undefined}
                  className={cn(
                    "truncate text-[13.5px]",
                    last ? "font-bold text-ink" : "font-semibold text-muted max-sm:hidden",
                  )}
                >
                  {item}
                </li>
              </Fragment>
            );
          })}
        </ol>
      </nav>

      <SyncStatus />
      <button
        type="button"
        onClick={refresh}
        disabled={overview.loading}
        aria-label="Muat ulang data"
        title="Muat ulang data"
        className={iconButtonClass()}
      >
        <RotateCw className={cn("size-[19px]", overview.loading && "animate-spin")} />
      </button>
      <button
        type="button"
        onClick={() => toast("Notifikasi untuk klinik segera hadir.")}
        aria-label="Notifikasi"
        title="Notifikasi"
        className={iconButtonClass()}
      >
        <Bell className="size-[19px]" />
      </button>
    </header>
  );
}

/** Penanda bahwa data tersambung langsung ke HP pasien (Supabase Realtime). */
function SyncStatus() {
  const { overview } = useClinic();
  const { error, updatedAt } = overview;

  let tone: Tone = "ok";
  let label = updatedAt ? `Langsung · ${formatTime(updatedAt)}` : "";
  if (error) {
    tone = "danger";
    label = updatedAt ? "Gagal memperbarui" : "Tidak terhubung";
  } else if (!updatedAt) {
    tone = "muted";
    label = "Memuat data…";
  }

  return (
    <span
      title="Data diperbarui otomatis saat pasien mencatat dari HP"
      className="mr-2 inline-flex items-center gap-1.5 rounded-full border border-line bg-white py-[5px] pr-3 pl-1.5 text-[12.5px] font-semibold whitespace-nowrap text-ink-soft tabular max-sm:hidden"
    >
      <PulseDot tone={tone} live={tone === "ok"} />
      {label}
    </span>
  );
}
