"use client";

import Link from "next/link";
import { CalendarDays, CalendarPlus, Check, Hospital, Stethoscope } from "lucide-react";
import { buttonClass, EmptyState, Panel, Pill } from "@/components/ui";
import { visitStatus } from "@/lib/clinic/agenda";
import type { PatientSummary } from "@/lib/clinic/patient";
import type { ControlVisit } from "@/lib/clinic/types";
import {
  daysBetweenDays,
  formatInstantDate,
  formatInstantTime,
  jakartaDay,
  relativeDayLabel,
  shortMonthName,
  shortWeekdayName,
} from "@/lib/time";
import { VISIT_STATUS_STYLE } from "./parts";

function VisitRow({ visit, now }: { visit: ControlVisit; now: Date }) {
  const status = visitStatus(visit, now);
  const style = VISIT_STATUS_STYLE[status];
  const days = daysBetweenDays(jakartaDay(now), jakartaDay(visit.date));

  return (
    <li className="flex items-start gap-3.5 px-3 py-3">
      <span className="flex w-[52px] shrink-0 flex-col items-center rounded-xl border border-line bg-sheet py-1.5 leading-tight">
        <span className="text-[10px] font-bold tracking-[0.06em] text-muted uppercase">{shortWeekdayName(jakartaDay(visit.date))}</span>
        <span className="text-lg font-extrabold tabular">{jakartaDay(visit.date).getUTCDate()}</span>
        <span className="text-[10.5px] font-semibold text-muted">{shortMonthName(jakartaDay(visit.date))}</span>
      </span>

      <div className="min-w-0 flex-1">
        <p className="text-[13.5px] font-extrabold">
          {formatInstantTime(visit.date)} WIB
          <span className="ml-2 font-semibold text-muted">{formatInstantDate(visit.date)}</span>
        </p>
        <p className="mt-0.5 truncate text-[13px] text-ink-soft">{visit.place}</p>
        {visit.doctor && (
          <p className="mt-0.5 flex items-center gap-1.5 truncate text-[12.5px] text-muted">
            <Stethoscope className="size-3.5 shrink-0" />
            {visit.doctor}
          </p>
        )}
        {visit.note && <p className="mt-1 text-[12.5px] leading-snug text-muted">“{visit.note}”</p>}
        <p className="mt-1.5 flex items-center gap-1.5 text-[11.5px] font-bold text-primary">
          <Hospital className="size-3.5 shrink-0" />
          <span className="truncate">
            {visit.clinicName ? `Dijadwalkan oleh ${visit.clinicName}` : "Dibuat pasien dari aplikasi HP"}
          </span>
        </p>
      </div>

      <div className="flex shrink-0 flex-col items-end gap-1.5">
        <Pill tone={style.tone}>{style.label}</Pill>
        {!visit.done && <span className="text-[11.5px] text-muted">{relativeDayLabel(days)}</span>}
        {visit.done && <Check className="size-4 text-ok" />}
      </div>
    </li>
  );
}

/** Tab Kontrol: riwayat dan jadwal kontrol pasien. */
export function KontrolTab({
  summary,
  patientId,
}: {
  summary: PatientSummary;
  patientId: string;
}) {
  const createLink = `/jadwal-kontrol?pasien=${encodeURIComponent(patientId)}`;
  const upcoming = summary.visitsUpcoming;
  const history = summary.visitsDone;

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-[15.5px] font-extrabold tracking-[-0.01em]">Jadwal kontrol pasien</h2>
          <p className="mt-0.5 text-[12.5px] text-muted">
            Jadwal yang dibuat di sini langsung muncul di HP pasien dan keluarganya.
          </p>
        </div>
        <Link href={createLink} className={buttonClass("primary")}>
          <CalendarPlus className="size-[18px]" />
          Buat jadwal kontrol
        </Link>
      </div>

      {summary.overdueVisit && (
        <div className="flex items-start gap-2.5 rounded-xl border border-danger/25 bg-danger/[0.06] px-4 py-3">
          <CalendarDays className="mt-px size-[18px] shrink-0 text-danger" />
          <p className="text-[13px] leading-relaxed font-semibold text-danger-ink">
            Jadwal {formatInstantDate(summary.overdueVisit.date)} di {summary.overdueVisit.place} sudah lewat dan belum
            ditandai selesai.
          </p>
        </div>
      )}

      <Panel
        title="Jadwal mendatang"
        subtitle={`${upcoming.length} jadwal belum selesai`}
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {upcoming.length === 0 ? (
          <EmptyState
            icon={CalendarDays}
            title="Belum ada jadwal mendatang"
            message="Buat jadwal kontrol supaya pasien dan keluarganya diingatkan dari HP."
            action={
              <Link href={createLink} className={buttonClass("outline", "sm")}>
                <CalendarPlus className="size-4" />
                Buat jadwal kontrol
              </Link>
            }
          />
        ) : (
          <ul className="divide-y divide-line/70">
            {upcoming.map((visit) => (
              <VisitRow key={visit.id} visit={visit} now={summary.now} />
            ))}
          </ul>
        )}
      </Panel>

      <Panel
        title="Riwayat kontrol"
        subtitle={`${history.length} kontrol sudah selesai`}
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {history.length === 0 ? (
          <EmptyState
            icon={CalendarDays}
            title="Belum ada riwayat kontrol"
            message="Jadwal yang ditandai selesai akan tersimpan di sini."
          />
        ) : (
          <ul className="divide-y divide-line/70">
            {history.map((visit) => (
              <VisitRow key={visit.id} visit={visit} now={summary.now} />
            ))}
          </ul>
        )}
      </Panel>

      <p className="text-[12.5px] text-muted">
        <Link href="/jadwal-kontrol" className="font-bold text-primary hover:underline">
          Buka agenda semua pasien
        </Link>
      </p>
    </div>
  );
}
