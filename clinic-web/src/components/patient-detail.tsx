"use client";

import Link from "next/link";
import { ArrowLeft, CalendarDays, CloudOff, HeartPulse, LayoutDashboard, Pill as PillIcon, UserX } from "lucide-react";
import { useId, useRef, useState, type KeyboardEvent } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import { Avatar, buttonClass, Card, cn, EmptyState, PageContainer, Pill, Skeleton } from "@/components/ui";
import { isApproved } from "@/lib/clinic/types";
import { formatShortDate } from "@/lib/format";
import { SoonPanel, type GhostLayout } from "./coming-soon";

const TABS: { label: string; icon: typeof LayoutDashboard; ghost: GhostLayout; items: string[] }[] = [
  {
    label: "Ringkasan",
    icon: LayoutDashboard,
    ghost: "summary",
    items: ["Kondisi pasien seminggu terakhir dalam satu layar", "Peringatan yang sedang aktif untuk pasien ini"],
  },
  {
    label: "Obat & kepatuhan",
    icon: PillIcon,
    ghost: "chart",
    items: ["Jadwal obat aktif (hanya dilihat, klinik tidak mengubah dosis)", "Riwayat minum obat 7 dan 30 hari"],
  },
  {
    label: "Catatan kesehatan",
    icon: HeartPulse,
    ghost: "chart",
    items: ["Grafik tensi dan gula darah", "Daftar keluhan yang dicatat pasien"],
  },
  {
    label: "Kontrol",
    icon: CalendarDays,
    ghost: "table",
    items: ["Riwayat dan jadwal kontrol pasien", "Membuat jadwal kontrol baru dari klinik"],
  },
];

/** Detail pasien (K4). Kerangka dan tab-nya sudah ada; isinya placeholder. */
export function PatientDetail({ id }: { id: string }) {
  const { overview, refresh } = useClinic();
  const [tab, setTab] = useState(0);
  const tabIds = useId();
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([]);
  const patient = overview.data.patients.find((p) => p.id === id);

  const back = (
    <Link
      href="/"
      className="-ml-2 inline-flex h-9 items-center gap-1.5 rounded-lg px-2 text-[13px] font-bold text-ink-soft transition-colors hover:bg-ink/[0.045] hover:text-ink"
    >
      <ArrowLeft className="size-[17px]" />
      Kembali ke beranda
    </Link>
  );

  if (!overview.updatedAt) {
    return (
      <PageContainer>
        {back}
        {overview.error ? (
          <Card className="mt-4 p-8">
            <EmptyState
              icon={CloudOff}
              title="Data belum bisa dimuat"
              message={overview.error}
              action={
                <button type="button" onClick={refresh} className={buttonClass("primary")}>
                  Coba lagi
                </button>
              }
            />
          </Card>
        ) : (
          <div className="mt-3 flex items-center gap-4" aria-busy aria-label="Memuat pasien">
            <Skeleton className="size-14 rounded-full" />
            <div className="flex-1">
              <Skeleton className="h-6 w-56" />
              <Skeleton className="mt-2.5 h-3 w-72 max-w-full" />
            </div>
          </div>
        )}
      </PageContainer>
    );
  }

  if (!patient || !isApproved(patient)) {
    return (
      <PageContainer>
        {back}
        <Card className="mt-4 p-8">
          <EmptyState
            icon={UserX}
            title="Pasien tidak ditemukan"
            message="Pasien ini tidak tertaut dengan klinik Anda, atau belum menyetujui tautannya dari aplikasi."
          />
        </Card>
      </PageContainer>
    );
  }

  function onTabKey(event: KeyboardEvent) {
    const step = event.key === "ArrowRight" ? 1 : event.key === "ArrowLeft" ? -1 : 0;
    if (!step) return;
    const next = (tab + step + TABS.length) % TABS.length;
    setTab(next);
    tabRefs.current[next]?.focus();
  }

  const current = TABS[tab];
  const meta = [patient.email, patient.approvedAt && `Tertaut sejak ${formatShortDate(patient.approvedAt)}`]
    .filter(Boolean)
    .join(" · ");

  return (
    <PageContainer className="pb-1">
      {back}
      <div className="mt-2 flex items-center gap-4">
        <Avatar name={patient.name} size={56} />
        <div className="min-w-0 flex-1">
          <h1 className="truncate text-2xl font-extrabold tracking-[-0.025em]">{patient.name}</h1>
          <p className="mt-0.5 truncate text-[13.5px] text-muted">{meta}</p>
        </div>
        <Pill tone="ok" dot className="shrink-0">
          Disetujui
        </Pill>
      </div>

      <div role="tablist" aria-label="Bagian detail pasien" className="mt-5 flex gap-1 overflow-x-auto border-b border-line">
        {TABS.map((item, i) => (
          <button
            key={item.label}
            ref={(element) => {
              tabRefs.current[i] = element;
            }}
            type="button"
            role="tab"
            id={`${tabIds}-tab-${i}`}
            aria-selected={i === tab}
            aria-controls={`${tabIds}-panel`}
            tabIndex={i === tab ? 0 : -1}
            onClick={() => setTab(i)}
            onKeyDown={onTabKey}
            className={cn(
              "relative h-11 shrink-0 px-3.5 text-sm whitespace-nowrap transition-colors",
              "after:absolute after:inset-x-2 after:bottom-0 after:h-0.5 after:rounded-full after:transition-colors",
              i === tab
                ? "font-bold text-ink after:bg-primary"
                : "font-semibold text-muted after:bg-transparent hover:text-ink-soft",
            )}
          >
            {item.label}
          </button>
        ))}
      </div>

      <div role="tabpanel" id={`${tabIds}-panel`} aria-labelledby={`${tabIds}-tab-${tab}`} className="pt-6">
        <SoonPanel
          key={tab}
          icon={current.icon}
          heading={current.label}
          stage="Tahap 3"
          codes={["K4"]}
          items={current.items}
          ghost={current.ghost}
          className="animate-enter"
        />
      </div>
    </PageContainer>
  );
}
