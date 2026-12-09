import type { LucideIcon } from "lucide-react";
import { CalendarDays, ChartColumn, CircleCheck, Clock, Users } from "lucide-react";
import { Card, cn, PageContainer, PageHeader, Pill } from "@/components/ui";

// Halaman yang belum dikerjakan. Isinya mengikuti rencana dashboard klinik
// (kode fitur K1–K10 dan tahap pengerjaannya).

/** Bentuk samar di belakang kartu, memberi gambaran tata letak halaman nanti. */
export type GhostLayout = "table" | "calendar" | "chart" | "summary";

interface SoonPage {
  title: string;
  description: string;
  icon: LucideIcon;
  stage: string;
  codes: string[];
  items: string[];
  ghost: GhostLayout;
}

export const SOON_PAGES = {
  pasien: {
    title: "Pasien",
    description: "Semua pasien klinik beserta kepatuhan, tensi terakhir, dan kontrol berikutnya.",
    icon: Users,
    stage: "Tahap 2",
    codes: ["K2", "K6"],
    items: [
      "Tabel pasien: kepatuhan 7 hari, dosis terlewat hari ini, tensi terakhir, dan kontrol berikutnya",
      "Pencarian, filter, dan pengurutan pasien",
      "Tambah pasien dengan kode undangan 6 huruf dari aplikasinya",
      "Status menunggu atau disetujui, serta lepas tautan pasien",
    ],
    ghost: "table",
  },
  kontrol: {
    title: "Jadwal kontrol",
    description: "Agenda kontrol semua pasien dan jadwal yang dibuat oleh klinik.",
    icon: CalendarDays,
    stage: "Tahap 4",
    codes: ["K5"],
    items: [
      "Agenda kontrol semua pasien per minggu",
      "Buat, ubah, dan hapus jadwal kontrol milik klinik",
      "Jadwal langsung muncul di HP pasien dan keluarga dengan nama klinik",
    ],
    ghost: "calendar",
  },
  laporan: {
    title: "Laporan",
    description: "Rekap dan fitur tambahan untuk kebutuhan laporan klinik.",
    icon: ChartColumn,
    stage: "Tahap 6 · Tambahan",
    codes: ["K8", "K9", "K10"],
    items: [
      "Unduh rekap pasien dan kepatuhan ke CSV",
      "Peringatan stok obat pasien yang diperkirakan habis dalam 7 hari",
      "Ringkasan AI mingguan, selalu dengan catatan bukan diagnosis",
    ],
    ghost: "chart",
  },
} satisfies Record<string, SoonPage>;

export function ComingSoonPage({ page }: { page: keyof typeof SOON_PAGES }) {
  const { title, description, ...panel } = SOON_PAGES[page];
  return (
    <PageContainer>
      <PageHeader title={title} description={description} />
      <SoonPanel heading={`${title} sedang disiapkan`} className="mt-6" {...panel} />
    </PageContainer>
  );
}

/** Kartu "segera hadir" di atas gambaran samar tata letak halamannya. */
export function SoonPanel({
  icon: Icon,
  heading,
  stage,
  codes,
  items,
  ghost,
  className,
}: Omit<SoonPage, "title" | "description"> & { heading: string; className?: string }) {
  return (
    <Card className={cn("relative isolate flex min-h-[520px] items-center justify-center overflow-hidden", className)}>
      <div aria-hidden className="absolute inset-x-0 top-0 -z-10 p-7">
        <Ghost layout={ghost} />
      </div>
      <div
        aria-hidden
        className="absolute inset-0 -z-10 bg-[radial-gradient(ellipse_at_center,rgb(255_255_255/0.94)_30%,rgb(255_255_255/0.6)_85%)]"
      />

      <div className="mx-5 my-10 w-full max-w-[460px] rounded-[20px] border border-line bg-white p-7 shadow-float">
        <div className="flex items-start justify-between gap-3">
          <span className="inline-flex size-12 shrink-0 items-center justify-center rounded-[14px] bg-[linear-gradient(135deg,#9c82ff,#7c5cfc_55%,#5a3be6)] text-white shadow-[inset_0_1px_0_rgb(255_255_255/0.25)]">
            <Icon className="size-6" />
          </span>
          <Pill tone="primary" icon={Clock}>
            Segera hadir · {stage}
          </Pill>
        </div>
        <h2 className="mt-[18px] text-[19px] font-extrabold tracking-[-0.02em]">{heading}</h2>
        <p className="mt-1.5 text-[13.5px] leading-relaxed text-muted">
          Halaman ini masih placeholder. Isinya dikerjakan di {stage} sesuai rencana dashboard klinik:
        </p>
        <ul className="mt-4 space-y-2.5">
          {items.map((item) => (
            <li key={item} className="flex gap-2.5 text-[13.5px] leading-snug text-ink-soft">
              <CircleCheck className="mt-px size-[17px] shrink-0 text-primary-light" />
              {item}
            </li>
          ))}
        </ul>
        <div className="mt-5 flex flex-wrap items-center gap-1.5 border-t border-line pt-4">
          <span className="mr-1 text-xs font-semibold text-muted">Kode fitur</span>
          {codes.map((code) => (
            <span
              key={code}
              className="rounded-md border border-line bg-sheet px-2 py-0.5 text-xs font-extrabold text-ink-soft"
            >
              {code}
            </span>
          ))}
        </div>
      </div>
    </Card>
  );
}

// ---------------------------------------------------------------------------
// Gambaran samar tata letak
// ---------------------------------------------------------------------------

function Bar({ width, height = 10, className }: { width: number | string; height?: number; className?: string }) {
  return <span className={cn("block rounded-[5px] bg-ghost", className)} style={{ width, height }} />;
}

function Box({ height, className }: { height: number; className?: string }) {
  return <span className={cn("block rounded-xl border border-line bg-sheet", className)} style={{ height }} />;
}

function Ghost({ layout }: { layout: GhostLayout }) {
  switch (layout) {
    case "table":
      return (
        <div>
          <div className="flex justify-between">
            <Bar width={220} height={36} />
            <Bar width={120} height={36} />
          </div>
          <div className="mt-6">
            {Array.from({ length: 9 }, (_, i) => (
              <div key={i} className="grid grid-cols-[30px_4fr_3fr_3fr_2fr] items-center gap-3.5 border-b border-line py-3.5">
                <span className="size-[30px] rounded-full bg-ghost" />
                <Bar width={120 + ((i * 37) % 60)} />
                <Bar width={70} />
                <Bar width={56} />
                <Bar width={64} height={18} className="justify-self-end" />
              </div>
            ))}
          </div>
        </div>
      );
    case "calendar":
      return (
        <div>
          <div className="flex justify-between">
            <Bar width={200} height={36} />
            <Bar width={180} height={36} />
          </div>
          <div className="mt-6 grid grid-cols-7 gap-3">
            {Array.from({ length: 7 }, (_, day) => (
              <div key={day} className="space-y-2.5">
                <Bar width={40} />
                {Array.from({ length: 1 + ((day * 5) % 3) }, (_, slot) => (
                  <Box key={slot} height={64 + (((day + slot) * 23) % 40)} />
                ))}
              </div>
            ))}
          </div>
        </div>
      );
    case "chart":
      return (
        <div>
          <div className="grid grid-cols-3 gap-4">
            {[0, 1, 2].map((i) => (
              <Box key={i} height={88} />
            ))}
          </div>
          <div className="mt-6 flex h-[260px] items-end gap-3.5">
            {[0.45, 0.6, 0.52, 0.7, 0.66, 0.8, 0.74, 0.58, 0.85, 0.9, 0.72, 0.95].map((h, i) => (
              <span key={i} className="flex-1 rounded-md bg-ghost" style={{ height: `${h * 100}%` }} />
            ))}
          </div>
        </div>
      );
    case "summary":
      return (
        <div>
          <div className="grid grid-cols-4 gap-4">
            {[0, 1, 2, 3].map((i) => (
              <Box key={i} height={96} />
            ))}
          </div>
          <div className="mt-4 grid grid-cols-5 gap-4">
            <Box height={280} className="col-span-3" />
            <Box height={280} className="col-span-2" />
          </div>
        </div>
      );
  }
}
