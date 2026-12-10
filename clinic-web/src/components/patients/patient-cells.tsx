import { Check } from "lucide-react";
import { cn, Pill, toneSolid, type Tone } from "@/components/ui";
import type { PatientAlert } from "@/lib/clinic/alerts";
import type { PatientRow } from "@/lib/clinic/patient-list";
import { recordLevel, recordValue } from "@/lib/clinic/types";
import { ADHERENCE_TARGET_PERCENT } from "@/lib/constants";
import {
  daysBetweenDays,
  formatInstantTime,
  instantWhenLabel,
  jakartaDay,
  jakartaParts,
  relativeDayLabel,
  shortMonthName,
  shortWeekdayName,
} from "@/lib/time";
import { recordLevelStyle } from "../overview/record-style";
import { ALERT_STYLE } from "./alert-style";

// Isi sel tabel pasien (K2). Dipakai juga di daftar "Perlu ditindaklanjuti".

const MUTED = "text-[12.5px] leading-snug text-muted";

export function adherenceTone(percent: number): Tone {
  if (percent >= ADHERENCE_TARGET_PERCENT) return "ok";
  return percent >= 50 ? "warn" : "danger";
}

/** "90%" dengan batang kecil dan "18/20 dosis". */
export function AdherenceCell({ row }: { row: PatientRow }) {
  const adherence = row.adherence;
  if (!adherence || adherence.percent === null) return <p className={MUTED}>Belum ada dosis</p>;
  const tone = adherenceTone(adherence.percent);
  return (
    <div className="min-w-0">
      <p className="flex items-baseline gap-1.5">
        <span className="text-[15px] font-extrabold tabular">{adherence.percent}%</span>
        <span className="truncate text-xs text-muted tabular">
          {adherence.taken}/{adherence.total} dosis
        </span>
      </p>
      <span
        role="img"
        aria-label={`Kepatuhan ${adherence.percent} persen`}
        className="mt-1.5 block h-1.5 w-full max-w-[110px] overflow-hidden rounded-full bg-ghost"
      >
        <span className={cn("block h-full rounded-full", toneSolid(tone))} style={{ width: `${adherence.percent}%` }} />
      </span>
    </div>
  );
}

export function MissedCell({ row }: { row: PatientRow }) {
  if (row.dosesToday === 0) return <p className={MUTED}>Tidak ada dosis</p>;
  if (row.missedToday === 0) {
    return (
      <p className="text-[13px] text-ink-soft tabular">
        <span className="font-extrabold">0</span>
        <span className="text-muted"> dari {row.dosesToday} dosis</span>
      </p>
    );
  }
  return (
    <div className="flex flex-col items-start gap-1">
      <Pill tone="danger" dot>
        {row.missedToday} dosis
      </Pill>
      <span className="text-xs text-muted tabular">dari {row.dosesToday} dosis hari ini</span>
    </div>
  );
}

export function TensiCell({ row, now }: { row: PatientRow; now: Date }) {
  const record = row.lastTensi;
  if (!record) return <p className={MUTED}>Belum ada (7 hari)</p>;
  const level = recordLevel(record);
  const style = recordLevelStyle(record);
  return (
    <div className="min-w-0">
      <p className="flex flex-wrap items-center gap-x-1.5 gap-y-1">
        <span className="tabular">
          <span className="text-[14px] font-extrabold">{recordValue(record)}</span>
          <span className="text-xs text-muted"> mmHg</span>
        </span>
        {level !== "normal" && <Pill tone={style.tone}>{style.label}</Pill>}
      </p>
      <p className="mt-0.5 truncate text-xs text-muted tabular">{instantWhenLabel(record.time, now)}</p>
    </div>
  );
}

export function VisitCell({ row, now }: { row: PatientRow; now: Date }) {
  const visit = row.nextVisit;
  if (!visit) return <p className={MUTED}>Belum ada jadwal</p>;
  const day = jakartaDay(visit.date);
  const days = daysBetweenDays(jakartaDay(now), day);
  // Jadwal dari HP hanya berisi tanggal (jam 00.00 WIB); jam ditampilkan hanya jika diisi.
  const { hour, minute } = jakartaParts(visit.date);
  const hasTime = hour !== 0 || minute !== 0;
  return (
    <div className="min-w-0">
      <p className="truncate text-[13.5px] font-bold tabular">
        {shortWeekdayName(day)}, {day.getUTCDate()} {shortMonthName(day)}
        {hasTime && ` · ${formatInstantTime(visit.date)}`}
      </p>
      <p
        title={visit.place}
        className={cn("mt-0.5 truncate text-xs", days <= 1 ? "font-bold text-primary" : "text-muted")}
      >
        {relativeDayLabel(days)} · {visit.place}
      </p>
    </div>
  );
}

/** Label peringatan, paling mendesak lebih dulu. Sisanya diringkas "+n". */
export function AlertPills({ alerts, max = 2 }: { alerts: PatientAlert[]; max?: number }) {
  if (alerts.length === 0) {
    return (
      <Pill tone="ok" icon={Check}>
        Aman
      </Pill>
    );
  }
  const shown = alerts.slice(0, max);
  const rest = alerts.slice(max);
  return (
    <span className="flex min-w-0 flex-wrap gap-1.5">
      {shown.map((alert) => (
        <span key={alert.kind} title={alert.detail} className="min-w-0">
          <Pill tone={ALERT_STYLE[alert.kind].tone} icon={ALERT_STYLE[alert.kind].icon}>
            {alert.title}
          </Pill>
        </span>
      ))}
      {rest.length > 0 && (
        <span title={rest.map((alert) => alert.title).join(", ")}>
          <Pill tone="muted">+{rest.length}</Pill>
        </span>
      )}
    </span>
  );
}
