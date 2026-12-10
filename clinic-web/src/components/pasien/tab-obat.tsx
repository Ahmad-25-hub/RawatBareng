"use client";

import { AlarmClockOff, CircleCheck, Lock, Pill as PillIcon } from "lucide-react";
import { Card, EmptyState, IconTile, Panel, Pill } from "@/components/ui";
import { indexDoseLogs } from "@/lib/clinic/adherence";
import { recentMissedDoses, schedulesForTab, type PatientDetail, type PatientSummary } from "@/lib/clinic/patient";
import type { MedicationSchedule, MedicationTime } from "@/lib/clinic/types";
import { formatDayShort, instantWhenLabel } from "@/lib/time";
import { AdherenceBar, Hint } from "./parts";

function timeText(times: MedicationTime[]): string {
  return times.map((time) => `${String(time.hour).padStart(2, "0")}.${String(time.minute).padStart(2, "0")}`).join(", ");
}

function ScheduleCard({ schedule }: { schedule: MedicationSchedule }) {
  return (
    <li className="rounded-xl border border-line bg-sheet px-3.5 py-3">
      <div className="flex items-start gap-3">
        <IconTile icon={PillIcon} tone="primary" size={32} />
        <div className="min-w-0 flex-1">
          <p className="text-[14px] font-extrabold">
            {schedule.medicineName}
            {schedule.strength ? <span className="font-semibold text-muted"> · {schedule.strength}</span> : null}
          </p>
          <p className="mt-0.5 text-[12.5px] text-ink-soft">
            {schedule.doseAmount} {schedule.doseUnit} · pukul {timeText(schedule.times)} WIB
          </p>
          <p className="mt-0.5 text-[12.5px] text-muted">
            {schedule.instruction || "Tanpa aturan pakai"}
            {schedule.note ? ` · ${schedule.note}` : ""}
          </p>
          <p className="mt-1 text-[11.5px] text-faint">
            {formatDayShort(schedule.startDate)} – {formatDayShort(schedule.endDate)}
          </p>
        </div>
        <Pill tone="muted">Hanya dilihat</Pill>
      </div>
    </li>
  );
}

/** Tab Obat dan kepatuhan: jadwal obat (read-only) dan riwayat minum 7/30 hari. */
export function ObatTab({ detail, summary }: { detail: PatientDetail; summary: PatientSummary }) {
  const { active, earlier } = schedulesForTab(detail.schedules, summary.now);
  const logsByKey = indexDoseLogs(detail.doseLogs);
  const missed = recentMissedDoses(detail.schedules, logsByKey, summary.now).slice(0, 8);

  return (
    <div className="space-y-5">
      <Card className="flex items-start gap-3 border-primary/15 bg-primary-soft/50 px-4 py-3.5">
        <Lock className="mt-px size-[18px] shrink-0 text-primary" />
        <div>
          <p className="text-[13.5px] font-bold">Diresepkan dokter, tidak dapat diubah dari dashboard</p>
          <p className="mt-0.5 text-[12.5px] leading-snug text-ink-soft">
            Jadwal obat diisi dari aplikasi pasien. Klinik hanya melihat dosis, aturan pakai, dan jam minum yang
            tersimpan.
          </p>
        </div>
      </Card>

      <div className="grid gap-4 @min-[560px]:grid-cols-2">
        <Card className="p-5">
          <div className="flex items-center justify-between gap-3">
            <p className="text-[13.5px] font-bold">Kepatuhan 7 hari</p>
            <Pill tone={summary.adherenceWeek.percent !== null && summary.adherenceWeek.percent < 80 ? "danger" : "ok"}>
              target 80%
            </Pill>
          </div>
          <p className="mt-1 text-[30px] leading-none font-extrabold tracking-[-0.03em] tabular">
            {summary.adherenceWeek.percent === null ? "—" : `${summary.adherenceWeek.percent}%`}
          </p>
          <div className="mt-3">
            <AdherenceBar adherence={summary.adherenceWeek} />
          </div>
        </Card>
        <Card className="p-5">
          <div className="flex items-center justify-between gap-3">
            <p className="text-[13.5px] font-bold">Kepatuhan 30 hari</p>
            <Pill tone="muted">{summary.adherenceMonth.total} dosis</Pill>
          </div>
          <p className="mt-1 text-[30px] leading-none font-extrabold tracking-[-0.03em] tabular">
            {summary.adherenceMonth.percent === null ? "—" : `${summary.adherenceMonth.percent}%`}
          </p>
          <div className="mt-3">
            <AdherenceBar adherence={summary.adherenceMonth} />
          </div>
        </Card>
      </div>

      <Panel
        title="Jadwal obat aktif"
        subtitle="Obat yang sedang berlaku hari ini"
        badge={<Pill tone="primary">{active.length} obat</Pill>}
        bodyClassName="@container px-3 pt-3 pb-3"
      >
        {active.length === 0 ? (
          <EmptyState
            icon={PillIcon}
            title="Belum ada jadwal obat aktif"
            message="Jadwal obat dibuat pasien dari aplikasi HP. Kalau pasien baru, jadwalnya belum diisi."
          />
        ) : (
          <ul className="space-y-2">
            {active.map((schedule) => (
              <ScheduleCard key={schedule.id} schedule={schedule} />
            ))}
          </ul>
        )}
      </Panel>

      {earlier.length > 0 && (
        <Panel
          title="Jadwal yang sudah berakhir"
          subtitle="Disimpan sebagai riwayat, tidak dipakai menghitung kepatuhan hari ini"
          bodyClassName="@container px-3 pt-3 pb-3"
        >
          <ul className="space-y-2 opacity-80">
            {earlier.map((schedule) => (
              <ScheduleCard key={schedule.id} schedule={schedule} />
            ))}
          </ul>
        </Panel>
      )}

      <Panel
        title="Dosis terlewat terbaru"
        subtitle="Tidak dijawab sampai 1 jam setelah jam minum"
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {missed.length === 0 ? (
          <EmptyState
            icon={CircleCheck}
            title="Tidak ada dosis terlewat"
            message="Tujuh hari terakhir semua dosis dijawab atau dilewati dengan sadar."
          />
        ) : (
          <ul className="divide-y divide-line/70">
            {missed.map((dose) => (
              <li key={dose.occurrence.doseKey} className="flex items-center gap-3 px-3 py-2.5">
                <IconTile icon={AlarmClockOff} tone="danger" size={30} />
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-bold">
                    {dose.occurrence.schedule.medicineName}
                    {dose.occurrence.schedule.strength ? ` ${dose.occurrence.schedule.strength}` : ""}
                  </p>
                  <p className="text-[12.5px] text-muted">{instantWhenLabel(dose.occurrence.dueAt, summary.now)}</p>
                </div>
                <Pill tone="danger">Tidak ada jawaban</Pill>
              </li>
            ))}
          </ul>
        )}
      </Panel>

      <Hint>
        Kepatuhan dihitung dari dosis yang statusnya sudah selesai. Dosis yang jamnya belum tiba atau baru lewat kurang
        dari 1 jam tidak menurunkan angka.
      </Hint>
    </div>
  );
}
