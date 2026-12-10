"use client";

import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import { CalendarCheck, CalendarPlus, Check, CloudOff, HeartPulse, RotateCw, TriangleExclamationPoint, UserPlus, Users } from "lucide-react";
import type { ReactNode } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import {
  buttonClass,
  Card,
  CardLink,
  EmptyState,
  IconTile,
  MiniBars,
  PageContainer,
  PageHeader,
  Pill,
  Skeleton,
  type Tone,
} from "@/components/ui";
import type { OverviewSummary } from "@/lib/clinic/overview";
import { formatDate, greeting, shortDay, shortMonth, shortName } from "@/lib/format";
import { FollowUpPanel } from "@/components/patients/follow-up-panel";
import { AgendaPanel, PatientsPanel, RecentRecordsPanel } from "./panels";

/**
 * Beranda dashboard klinik: ringkasan angka, catatan kesehatan terbaru,
 * agenda kontrol, dan daftar pasien.
 */
export function OverviewPage() {
  const { user, clinic, overview, summary, now, refresh } = useClinic();

  return (
    <PageContainer>
      <PageHeader
        title={now ? `${greeting(now)}, ${shortName(user.name)}` : <Skeleton className="my-1 h-7 w-64" />}
        description={
          <>
            {now ? formatDate(now) : "Hari ini"} · Ringkasan pasien {clinic.name}
          </>
        }
        actions={
          <>
            <Link href="/jadwal-kontrol" className={buttonClass("outline")}>
              <CalendarPlus className="size-[18px]" />
              Buat jadwal kontrol
            </Link>
            <Link href="/pasien?tambah=1" className={buttonClass("primary")}>
              <UserPlus className="size-[18px]" />
              Tambah pasien
            </Link>
          </>
        }
      />

      <div className="mt-6">
        {overview.updatedAt && summary ? (
          <OverviewContent summary={summary} />
        ) : overview.error ? (
          <Card className="p-8">
            <EmptyState
              icon={CloudOff}
              title="Data belum bisa dimuat"
              message={overview.error}
              action={
                <button type="button" onClick={refresh} disabled={overview.loading} className={buttonClass("primary")}>
                  <RotateCw className={overview.loading ? "size-[18px] animate-spin" : "size-[18px]"} />
                  Coba lagi
                </button>
              }
            />
          </Card>
        ) : (
          <OverviewSkeleton />
        )}
      </div>
    </PageContainer>
  );
}

function OverviewContent({ summary }: { summary: OverviewSummary }) {
  const { overview } = useClinic();
  const pending = summary.pendingPatients.length;
  const today = summary.visitsToday.length;
  const next = summary.upcomingVisits[0];
  const outOfRange = summary.readingsOutOfRange.length;
  const { tensi, gulaDarah, keluhan } = summary.counts;

  return (
    <div className="space-y-5">
      <div className="grid gap-4 @min-[560px]:grid-cols-2 @min-[1040px]:grid-cols-4">
        <KpiCard
          label="Pasien dipantau"
          value={summary.approvedPatients.length}
          icon={Users}
          tone="primary"
          href="/pasien"
          caption={
            pending > 0 ? (
              <Pill tone="warn" dot>
                {pending} menunggu persetujuan
              </Pill>
            ) : (
              <Caption>Semua tautan sudah disetujui</Caption>
            )
          }
        />
        <KpiCard
          label="Kontrol minggu ini"
          value={summary.visitsThisWeek.length}
          icon={CalendarCheck}
          tone="info"
          href="/jadwal-kontrol"
          caption={
            today > 0 ? (
              <Pill tone="info" dot>
                {today} jadwal hari ini
              </Pill>
            ) : (
              <Caption>
                {next
                  ? `Berikutnya ${shortDay(next.date)}, ${next.date.getDate()} ${shortMonth(next.date)}`
                  : "Belum ada jadwal mendatang"}
              </Caption>
            )
          }
        />
        <KpiCard
          label="Catatan kesehatan · 7 hari"
          value={overview.data.records.length}
          icon={HeartPulse}
          tone="magenta"
          chart={
            <MiniBars
              values={summary.recordsPerDay}
              tone="magenta"
              label={`Jumlah catatan per hari, 7 hari terakhir: ${summary.recordsPerDay.join(", ")}`}
            />
          }
          caption={
            <Caption>
              {tensi} tensi · {gulaDarah} gula darah · {keluhan} keluhan
            </Caption>
          }
        />
        <KpiCard
          label="Angka di luar batas"
          value={outOfRange}
          icon={TriangleExclamationPoint}
          tone={outOfRange > 0 ? "danger" : "ok"}
          caption={
            outOfRange > 0 ? (
              <Pill tone="danger" dot>
                Dari {summary.patientsOutOfRange} pasien · 7 hari
              </Pill>
            ) : (
              <Pill tone="ok" icon={Check}>
                Semua dalam batas
              </Pill>
            )
          }
        />
      </div>

      <div className="grid gap-5 @min-[1040px]:grid-cols-5">
        <RecentRecordsPanel summary={summary} className="@min-[1040px]:col-span-3" />
        <AgendaPanel summary={summary} className="@min-[1040px]:col-span-2" />
      </div>

      <div className="grid gap-5 @min-[1040px]:grid-cols-5">
        <FollowUpPanel className="@min-[1040px]:col-span-3" />
        <PatientsPanel summary={summary} className="@min-[1040px]:col-span-2" />
      </div>
    </div>
  );
}

function Caption({ children }: { children: ReactNode }) {
  return <p className="text-[12.5px] leading-snug text-muted">{children}</p>;
}

/** Kartu angka ringkasan di baris atas beranda. */
function KpiCard({
  label,
  value,
  icon,
  tone,
  caption,
  chart,
  href,
}: {
  label: string;
  value: number;
  icon: LucideIcon;
  tone: Tone;
  caption: ReactNode;
  chart?: ReactNode;
  href?: string;
}) {
  const body = (
    <>
      <div className="flex items-center gap-2">
        <p className="min-w-0 flex-1 truncate text-[13px] font-semibold text-muted">{label}</p>
        <IconTile icon={icon} tone={tone} size={34} />
      </div>
      <div className="mt-2.5 flex items-end gap-3">
        <p className="flex-1 text-[32px] leading-[1.1] font-extrabold tracking-[-0.03em] tabular">{value}</p>
        {chart}
      </div>
      <div className="mt-3 flex">{caption}</div>
    </>
  );
  return href ? (
    <CardLink href={href} className="p-5">
      {body}
    </CardLink>
  ) : (
    <Card className="p-5">{body}</Card>
  );
}

function OverviewSkeleton() {
  const panel = (rows: number) => (
    <Card className="p-5">
      <Skeleton className="h-3.5 w-44" />
      <Skeleton className="mt-2.5 h-2.5 w-60" />
      <div className="mt-5 space-y-[18px]">
        {Array.from({ length: rows }, (_, i) => (
          <div key={i} className="flex items-center gap-3">
            <Skeleton className="size-8 rounded-full" />
            <Skeleton className="h-3 flex-1" />
            <Skeleton className="ml-6 h-3 w-16" />
          </div>
        ))}
      </div>
    </Card>
  );

  return (
    <div className="space-y-5" aria-busy aria-label="Memuat ringkasan">
      <div className="grid gap-4 @min-[560px]:grid-cols-2 @min-[1040px]:grid-cols-4">
        {[0, 1, 2, 3].map((i) => (
          <Card key={i} className="p-5">
            <div className="flex items-center justify-between">
              <Skeleton className="h-3 w-28" />
              <Skeleton className="size-[34px] rounded-[10px]" />
            </div>
            <Skeleton className="mt-3 h-[30px] w-14" />
            <Skeleton className="mt-3.5 h-3 w-36" />
          </Card>
        ))}
      </div>
      <div className="grid gap-5 @min-[1040px]:grid-cols-5">
        <div className="@min-[1040px]:col-span-3">{panel(6)}</div>
        <div className="@min-[1040px]:col-span-2">{panel(5)}</div>
      </div>
    </div>
  );
}
