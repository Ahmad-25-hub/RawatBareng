import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Card, cn, IconTile, Pill, type Tone } from "@/components/ui";
import type { VisitStatus } from "@/lib/clinic/agenda";
import type { Adherence } from "@/lib/clinic/adherence";
import type { DoseStatus } from "@/lib/clinic/types";
import type { WarningTone } from "@/lib/clinic/warnings";

// Potongan tampilan yang dipakai beberapa tab detail pasien.

export const DOSE_STATUS_STYLE: Record<DoseStatus, { label: string; tone: Tone }> = {
  belum: { label: "Belum dijawab", tone: "muted" },
  ditunda: { label: "Ditunda", tone: "warn" },
  sudah: { label: "Sudah diminum", tone: "ok" },
  dilewati: { label: "Dilewati", tone: "warn" },
  terlewat: { label: "Terlewat", tone: "danger" },
};

export const VISIT_STATUS_STYLE: Record<VisitStatus, { label: string; tone: Tone }> = {
  "akan-datang": { label: "Akan datang", tone: "info" },
  "hari-ini": { label: "Hari ini", tone: "primary" },
  terlewat: { label: "Terlewat", tone: "danger" },
  selesai: { label: "Selesai", tone: "ok" },
};

export function warningTone(tone: WarningTone): Tone {
  return tone;
}

/** Kartu kecil berisi satu angka penting. */
export function StatTile({
  label,
  icon,
  tone,
  value,
  unit,
  caption,
  children,
}: {
  label: string;
  icon: LucideIcon;
  tone: Tone;
  value: ReactNode;
  unit?: string;
  caption?: ReactNode;
  children?: ReactNode;
}) {
  return (
    <Card className="flex min-w-0 flex-col p-[18px]">
      <div className="flex items-center gap-2">
        <p className="min-w-0 flex-1 text-[13px] font-semibold text-muted">{label}</p>
        <IconTile icon={icon} tone={tone} size={32} />
      </div>
      <div className="mt-2.5 flex flex-wrap items-baseline gap-x-1.5">
        <span className="text-[26px] leading-[1.15] font-extrabold tracking-[-0.02em] tabular">{value}</span>
        {unit && <span className="text-[13px] font-semibold text-muted">{unit}</span>}
      </div>
      {caption && <div className="mt-2 text-[12.5px] leading-snug text-muted">{caption}</div>}
      {children}
    </Card>
  );
}

/** Batang kepatuhan 0–100%. */
export function AdherenceBar({ adherence }: { adherence: Adherence }) {
  const percent = adherence.percent;
  const tone: Tone = percent === null ? "muted" : percent >= 80 ? "ok" : percent >= 50 ? "warn" : "danger";
  const width = percent === null ? 0 : Math.min(100, Math.max(0, percent));
  const fill = tone === "ok" ? "bg-ok" : tone === "warn" ? "bg-warn" : tone === "danger" ? "bg-danger" : "bg-ghost";

  return (
    <div>
      <span className="text-[12.5px] font-semibold text-muted">
        {adherence.total === 0 ? "Belum ada dosis yang selesai" : `${adherence.taken} dari ${adherence.total} dosis`}
      </span>
      <div
        role="img"
        aria-label={percent === null ? "Belum ada data kepatuhan" : `Kepatuhan ${percent} persen`}
        className="mt-1.5 h-2 overflow-hidden rounded-full bg-ghost"
      >
        <span className={cn("block h-full rounded-full transition-[width]", fill)} style={{ width: `${width}%` }} />
      </div>
    </div>
  );
}

/** Keterangan abu-abu kecil, dipakai di bawah judul. */
export function Hint({ children }: { children: ReactNode }) {
  return <p className="text-[12.5px] leading-snug text-muted">{children}</p>;
}

/** Penanda data yang tidak boleh diubah dari dashboard. */
export function ReadOnlyNote({ children }: { children: ReactNode }) {
  return <Pill tone="muted">{children}</Pill>;
}
