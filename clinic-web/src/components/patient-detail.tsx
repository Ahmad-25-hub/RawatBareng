"use client";

import Link from "next/link";
import {
  ArrowLeft,
  CalendarDays,
  CalendarPlus,
  CloudOff,
  HeartPulse,
  LayoutDashboard,
  Pill as PillIcon,
  RotateCw,
  UserX,
} from "lucide-react";
import { useEffect, useId, useMemo, useRef, useState, useSyncExternalStore, type KeyboardEvent } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import { Avatar, buttonClass, Card, cn, EmptyState, PageContainer, Pill, Skeleton } from "@/components/ui";
import { summarizePatient } from "@/lib/clinic/patient";
import { createPatientRemote } from "@/lib/clinic/patient-remote";
import { PatientDetailStore } from "@/lib/clinic/patient-store";
import { isApproved } from "@/lib/clinic/types";
import { getBrowserClient } from "@/lib/supabase/browser";
import { formatDayShort } from "@/lib/time";
import { CatatanTab } from "./pasien/tab-catatan";
import { KontrolTab } from "./pasien/tab-kontrol";
import { ObatTab } from "./pasien/tab-obat";
import { warningTone } from "./pasien/parts";
import { RingkasanTab } from "./pasien/tab-ringkasan";

const TABS = [
  { label: "Ringkasan", icon: LayoutDashboard },
  { label: "Obat & kepatuhan", icon: PillIcon },
  { label: "Catatan kesehatan", icon: HeartPulse },
  { label: "Kontrol", icon: CalendarDays },
];

/**
 * Detail pasien (K4): empat tab sesuai dokumen bagian 4.2.
 *
 * Data pasien dimuat di browser lewat sesi petugas klinik, jadi RLS tetap
 * berlaku. Pasien yang belum menyetujui tautan, atau milik klinik lain, tidak
 * pernah tampil di sini.
 */
export function PatientDetail({ id }: { id: string }) {
  const { clinic, overview, now, refresh } = useClinic();
  const [tab, setTab] = useState(0);
  const tabIds = useId();
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([]);

  const [store] = useState(
    () => new PatientDetailStore(clinic.id, id, createPatientRemote(getBrowserClient)),
  );
  const detail = useSyncExternalStore(store.subscribe, store.getSnapshot, store.getServerSnapshot);

  useEffect(() => {
    void store.start();
    return () => store.stop();
  }, [store]);

  // Ringkasan dihitung dengan jam perangkat; null selama dirender di server.
  const summary = useMemo(() => (now && detail.data ? summarizePatient(detail.data, now) : null), [now, detail.data]);

  const patient = overview.data.patients.find((item) => item.id === id);
  const back = (
    <Link
      href="/pasien"
      className="-ml-2 inline-flex h-9 items-center gap-1.5 rounded-lg px-2 text-[13px] font-bold text-ink-soft transition-colors hover:bg-ink/[0.045] hover:text-ink"
    >
      <ArrowLeft className="size-[17px]" />
      Kembali ke daftar pasien
    </Link>
  );

  // Daftar pasien belum selesai dimuat.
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

  const meta = [patient.email, patient.approvedAt ? `Tertaut sejak ${formatDayShort(patient.approvedAt)}` : null]
    .filter(Boolean)
    .join(" · ");

  return (
    <PageContainer className="pb-1">
      {back}

      <div className="mt-2 flex flex-wrap items-start gap-4">
        <Avatar name={patient.name} size={56} />
        <div className="min-w-0 flex-1">
          <h1 className="truncate text-2xl font-extrabold tracking-[-0.025em]">{patient.name}</h1>
          <p className="mt-0.5 truncate text-[13.5px] text-muted">{meta || "Pasien klinik"}</p>          {summary && summary.warnings.length > 0 && (
            <div className="mt-2 flex flex-wrap items-center gap-1.5">
              {summary.warnings.slice(0, 3).map((warning) => (
                <Pill key={warning.code} tone={warningTone(warning.tone)} dot>
                  {warning.label}
                </Pill>
              ))}
              {summary.warnings.length > 3 && <Pill tone="muted">+{summary.warnings.length - 3}</Pill>}
            </div>
          )}
        </div>
        <div className="flex shrink-0 flex-wrap items-center gap-2">
          <Pill tone="ok" dot>
            Disetujui
          </Pill>
          <button
            type="button"
            onClick={() => void store.refresh()}
            disabled={detail.loading}
            aria-label="Muat ulang data pasien"
            title="Muat ulang data pasien"
            className={buttonClass("outline", "md", "px-3")}
          >
            <RotateCw className={cn("size-[18px]", detail.loading && "animate-spin")} />
          </button>
          <Link href={`/jadwal-kontrol?pasien=${encodeURIComponent(patient.id)}`} className={buttonClass("primary")}>
            <CalendarPlus className="size-[18px]" />
            Buat jadwal kontrol
          </Link>
        </div>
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
        {detail.error ? (
          <Card className="p-8">
            <EmptyState
              icon={CloudOff}
              title="Data pasien belum bisa dimuat"
              message={detail.error}
              action={
                <button type="button" onClick={() => void store.refresh()} className={buttonClass("primary")}>
                  Coba lagi
                </button>
              }
            />
          </Card>
        ) : detail.updatedAt && !detail.data ? (
          <Card className="p-8">
            <EmptyState
              icon={UserX}
              title="Pasien tidak ditemukan"
              message="Pasien ini tidak tertaut dengan klinik Anda, atau tautannya sudah diputus."
            />
          </Card>
        ) : !summary || !detail.data ? (
          <TabSkeleton />
        ) : (
          <div key={tab} className="animate-enter">
            {tab === 0 && <RingkasanTab summary={summary} patientId={patient.id} />}
            {tab === 1 && <ObatTab detail={detail.data} summary={summary} />}
            {tab === 2 && <CatatanTab summary={summary} />}
            {tab === 3 && <KontrolTab summary={summary} patientId={patient.id} />}
          </div>
        )}
      </div>
    </PageContainer>
  );
}

/** Tombol coba lagi sebelum store beranda tersedia (jarang terjadi). */
function TabSkeleton() {
  return (
    <div className="space-y-5" aria-busy aria-label="Memuat data pasien">
      <div className="grid gap-4 @min-[560px]:grid-cols-2 @min-[1040px]:grid-cols-4">
        {[0, 1, 2, 3].map((i) => (
          <Card key={i} className="p-[18px]">
            <Skeleton className="h-3 w-24" />
            <Skeleton className="mt-4 h-7 w-20" />
            <Skeleton className="mt-3 h-3 w-32" />
          </Card>
        ))}
      </div>
      <div className="grid gap-5 @min-[1040px]:grid-cols-5">
        <Card className="p-5 @min-[1040px]:col-span-3">
          <Skeleton className="h-4 w-40" />
          <div className="mt-5 space-y-4">
            {[0, 1, 2].map((i) => (
              <div key={i} className="flex items-center gap-3">
                <Skeleton className="size-8 rounded-xl" />
                <Skeleton className="h-3 flex-1" />
              </div>
            ))}
          </div>
        </Card>
        <Card className="p-5 @min-[1040px]:col-span-2">
          <Skeleton className="h-4 w-32" />
          <Skeleton className="mt-4 h-3 w-full" />
          <Skeleton className="mt-2 h-3 w-2/3" />
        </Card>
      </div>
    </div>
  );
}
