"use client";

import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import {
  AlarmClockOff,
  CalendarDays,
  CalendarPlus,
  CircleCheck,
  Droplet,
  HeartPulse,
  MessageCircle,
  Pill as PillIcon,
  TrendingDown,
  TriangleExclamationPoint,
} from "lucide-react";
import { recordLevelStyle } from "@/components/overview/record-style";
import { buttonClass, Card, EmptyState, IconTile, Panel, Pill } from "@/components/ui";
import type { PatientSummary } from "@/lib/clinic/patient";
import { recordUnit, recordValue } from "@/lib/clinic/types";
import type { PatientWarning } from "@/lib/clinic/warnings";
import {
  daysBetweenDays,
  formatInstantDate,
  formatInstantTime,
  instantWhenLabel,
  jakartaDay,
  relativeDayLabel,
} from "@/lib/time";
import { DOSE_STATUS_STYLE, Hint, StatTile, warningTone } from "./parts";

const WARNING_ICONS: Record<PatientWarning["code"], LucideIcon> = {
  kepatuhan: TrendingDown,
  dosis: AlarmClockOff,
  tensi: HeartPulse,
  gula: Droplet,
  keluhan: MessageCircle,
  kontrol: CalendarDays,
};

/** Tab Ringkasan: kondisi pasien dalam satu layar. */
export function RingkasanTab({ summary, patientId }: { summary: PatientSummary; patientId: string }) {
  const adherence = summary.adherenceWeek;
  const tensi = summary.latestTensi;
  const sugar = summary.latestSugar;
  const complaint = summary.latestComplaint;
  const next = summary.nextVisit;
  const nextDays = next ? daysBetweenDays(jakartaDay(summary.now), jakartaDay(next.date)) : 0;
  const lowAdherence = adherence.percent !== null && adherence.percent < 80;
  const missedTimes = [...new Set(summary.missedToday.map((dose) => formatInstantTime(dose.occurrence.dueAt)))];

  return (
    <div className="space-y-5">
      <div className="grid gap-4 @min-[560px]:grid-cols-2 @min-[1040px]:grid-cols-4">
        <StatTile
          label="Kepatuhan 7 hari"
          icon={TrendingDown}
          tone={lowAdherence ? "danger" : adherence.percent === null ? "muted" : "ok"}
          value={adherence.percent === null ? "—" : `${adherence.percent}%`}
          caption={
            adherence.percent === null
              ? "Belum ada dosis yang selesai"
              : `${adherence.taken} dari ${adherence.total} dosis · target 80%`
          }
        />
        <StatTile
          label="Dosis terlewat hari ini"
          icon={AlarmClockOff}
          tone={summary.missedToday.length > 0 ? "danger" : "ok"}
          value={summary.missedToday.length}
          unit="dosis"
          caption={
            summary.missedToday.length > 0
              ? `Lewat 1 jam tanpa jawaban · pukul ${missedTimes.join(", ")}`
              : "Tidak ada dosis terlewat"
          }
        />
        <StatTile
          label="Tensi terakhir"
          icon={HeartPulse}
          tone={tensi ? (recordLevelStyle(tensi).tone === "danger" ? "danger" : "primary") : "muted"}
          value={tensi ? recordValue(tensi) : "—"}
          unit={tensi ? recordUnit("tensi") : undefined}
          caption={tensi ? instantWhenLabel(tensi.time, summary.now) : "Belum ada catatan"}
        />
        <StatTile
          label="Gula darah terakhir"
          icon={Droplet}
          tone={sugar ? (recordLevelStyle(sugar).tone === "danger" ? "danger" : "magenta") : "muted"}
          value={sugar?.sugar ?? "—"}
          unit={sugar ? recordUnit("gulaDarah") : undefined}
          caption={sugar ? instantWhenLabel(sugar.time, summary.now) : "Belum ada catatan"}
        />
      </div>

      <div className="grid gap-5 @min-[1040px]:grid-cols-5">
        <Panel
          title="Peringatan aktif"
          subtitle="Aturan dokumen bagian 4.1, ambangnya sama dengan aplikasi HP"
          badge={
            summary.warnings.length > 0 ? (
              <Pill tone="danger" dot>
                {summary.warnings.length} peringatan
              </Pill>
            ) : (
              <Pill tone="ok" icon={CircleCheck}>
                Aman
              </Pill>
            )
          }
          className="@min-[1040px]:col-span-3"
          bodyClassName="@container px-2 pt-2.5 pb-2"
        >
          {summary.warnings.length === 0 ? (
            <EmptyState
              icon={CircleCheck}
              title="Tidak ada peringatan aktif"
              message="Kepatuhan, tensi, gula darah, keluhan, dan jadwal kontrol pasien ini dalam batas."
              action={
                <Link href="/jadwal-kontrol" className={buttonClass("outline", "sm")}>
                  <CalendarDays className="size-4" />
                  Lihat agenda kontrol
                </Link>
              }
            />
          ) : (
            <ul className="space-y-0.5">
              {summary.warnings.map((warning) => {
                const Icon = WARNING_ICONS[warning.code];
                return (
                  <li key={warning.code} className="flex items-start gap-3 rounded-xl px-3 py-2.5">
                    <IconTile icon={Icon} tone={warningTone(warning.tone)} size={32} />
                    <div className="min-w-0 flex-1">
                      <p className="text-[13.5px] font-bold">{warning.label}</p>
                      <p className="mt-0.5 text-[12.5px] leading-snug text-muted">{warning.detail}</p>
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
        </Panel>

        <div className="space-y-5 @min-[1040px]:col-span-2">
          <Panel
            title="Kontrol berikutnya"
            action={
              <Link href={`/jadwal-kontrol?pasien=${encodeURIComponent(patientId)}`} className={buttonClass("ghost", "sm")}>
                <CalendarPlus className="size-4" />
                Buat
              </Link>
            }
            bodyClassName="px-4 pt-3 pb-3.5"
          >
            {next ? (
              <div>
                <p className="text-[14px] font-extrabold">{formatInstantDate(next.date)}</p>
                <p className="mt-0.5 text-[12.5px] text-muted">{formatInstantTime(next.date)} WIB</p>
                <p className="mt-2 text-[13px] text-ink-soft">
                  {next.place}
                  {next.doctor ? ` · ${next.doctor}` : ""}
                </p>
                <div className="mt-2.5 flex flex-wrap items-center gap-1.5">
                  <Pill tone="primary">{relativeDayLabel(nextDays)}</Pill>
                  <Hint>
                    {next.clinicName ? `Dijadwalkan oleh ${next.clinicName}` : "Dibuat dari aplikasi HP pasien"}
                  </Hint>
                </div>
              </div>
            ) : (
              <EmptyState
                icon={CalendarDays}
                title="Belum ada jadwal mendatang"
                message="Buat jadwal kontrol supaya muncul di HP pasien dan keluarganya."
              />
            )}
          </Panel>

          <Panel title="Keluhan terbaru" bodyClassName="px-4 pt-3 pb-3.5">
            {complaint ? (
              <div>
                <p className="text-[13.5px] leading-relaxed font-semibold">“{complaint.note || "Tanpa catatan"}”</p>
                <p className="mt-1.5 text-[12.5px] text-muted">{instantWhenLabel(complaint.time, summary.now)}</p>
              </div>
            ) : (
              <EmptyState
                icon={MessageCircle}
                title="Belum ada keluhan"
                message="Keluhan yang dicatat pasien dari HP akan muncul di sini."
              />
            )}
          </Panel>
        </div>
      </div>

      <Panel
        title="Dosis hari ini"
        subtitle={`${summary.today.length} dosis menurut jadwal obat yang berlaku`}
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {summary.today.length === 0 ? (
          <EmptyState
            icon={PillIcon}
            title="Tidak ada dosis hari ini"
            message="Pasien ini tidak punya jadwal obat yang berlaku hari ini."
          />
        ) : (
          <ul className="divide-y divide-line/70">
            {summary.today.map((dose) => {
              const style = DOSE_STATUS_STYLE[dose.status];
              return (
                <li key={dose.occurrence.doseKey} className="flex items-center gap-3 px-3 py-2.5">
                  <span className="w-12 shrink-0 text-[13px] font-extrabold tabular">
                    {formatInstantTime(dose.occurrence.dueAt)}
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-[13.5px] font-bold">
                      {dose.occurrence.schedule.medicineName}
                      {dose.occurrence.schedule.strength ? ` ${dose.occurrence.schedule.strength}` : ""}
                    </span>
                    <span className="block truncate text-[12.5px] text-muted">
                      {dose.occurrence.schedule.doseAmount} {dose.occurrence.schedule.doseUnit} ·{" "}
                      {dose.occurrence.schedule.instruction || "Tanpa aturan pakai"}
                    </span>
                  </span>
                  <Pill tone={style.tone}>{style.label}</Pill>
                </li>
              );
            })}
          </ul>
        )}
      </Panel>

      <Card className="flex items-start gap-2.5 border-primary/15 bg-primary-soft/50 px-4 py-3">
        <TriangleExclamationPoint className="mt-px size-[18px] shrink-0 text-primary" />
        <p className="text-[12.5px] leading-relaxed text-ink-soft">
          Angka di halaman ini dihitung dari catatan pasien di aplikasi HP. Dashboard klinik tidak mengubah obat, dosis,
          maupun catatan kesehatan.
        </p>
      </Card>
    </div>
  );
}
