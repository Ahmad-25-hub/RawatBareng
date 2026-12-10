"use client";

import { ArrowDown, ArrowUp, Droplet, HeartPulse, MessageCircle } from "lucide-react";
import { useMemo, useState } from "react";
import { recordLevelStyle, recordTypeStyle } from "@/components/overview/record-style";
import { cn, EmptyState, Panel, Pill } from "@/components/ui";
import type { PatientSummary } from "@/lib/clinic/patient";
import { recordUnit, recordValue } from "@/lib/clinic/types";
import { formatInstantDateTime, instantWhenLabel } from "@/lib/time";
import { SugarChart, TensiChart } from "./charts";
import { Hint } from "./parts";

type Range = 7 | 30;
type SortKey = "time" | "type";

const COLUMNS = "grid-cols-[5fr_3fr_3fr_4fr]";

/** Tab Catatan kesehatan: grafik, keluhan, dan tabel riwayat mentah. */
export function CatatanTab({ summary }: { summary: PatientSummary }) {
  const [range, setRange] = useState<Range>(7);
  const [sort, setSort] = useState<{ key: SortKey; ascending: boolean }>({ key: "time", ascending: false });

  const records = range === 7 ? summary.recordsWeek : summary.recordsMonth;
  const tensi = records.filter((record) => record.type === "tensi");
  const sugar = records.filter((record) => record.type === "gulaDarah");
  const complaints = records.filter((record) => record.type === "keluhan");

  const sorted = useMemo(() => {
    const direction = sort.ascending ? 1 : -1;
    return [...records].sort((a, b) => {
      if (sort.key === "type") {
        const byType = recordTypeStyle(a.type).label.localeCompare(recordTypeStyle(b.type).label);
        if (byType !== 0) return byType * direction;
      }
      return (a.time.getTime() - b.time.getTime()) * direction;
    });
  }, [records, sort]);

  function toggleSort(key: SortKey) {
    setSort((current) =>
      current.key === key ? { key, ascending: !current.ascending } : { key, ascending: key === "time" ? false : true },
    );
  }

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-[15.5px] font-extrabold tracking-[-0.01em]">Catatan dari aplikasi HP</h2>
          <Hint>Garis putus-putus menandai ambang 140/90 mmHg dan 200/70 mg/dL.</Hint>
        </div>
        <div role="group" aria-label="Rentang catatan" className="flex rounded-xl border border-line bg-white p-0.5 shadow-card">
          {([7, 30] as const).map((option) => (
            <button
              key={option}
              type="button"
              aria-pressed={range === option}
              onClick={() => setRange(option)}
              className={cn(
                "h-8 rounded-[10px] px-3 text-[12.5px] font-bold transition-colors",
                range === option ? "bg-primary text-white shadow-button" : "text-ink-soft hover:bg-ink/[0.04]",
              )}
            >
              {option} hari
            </button>
          ))}
        </div>
      </div>

      <div className="grid gap-5 @min-[1040px]:grid-cols-2">
        <Panel
          title="Tensi"
          subtitle={`${tensi.length} catatan · sistol dan diastol (mmHg)`}
          badge={<Pill tone="primary">140/90</Pill>}
          bodyClassName="px-2 pt-3 pb-2"
        >
          {tensi.length === 0 ? (
            <EmptyState
              icon={HeartPulse}
              title="Belum ada catatan tensi"
              message={`Pasien belum mencatat tensi dalam ${range} hari terakhir.`}
            />
          ) : (
            <TensiChart records={tensi} />
          )}
        </Panel>

        <Panel
          title="Gula darah"
          subtitle={`${sugar.length} catatan · mg/dL`}
          badge={<Pill tone="magenta">200 / 70</Pill>}
          bodyClassName="px-2 pt-3 pb-2"
        >
          {sugar.length === 0 ? (
            <EmptyState
              icon={Droplet}
              title="Belum ada catatan gula darah"
              message={`Pasien belum mencatat gula darah dalam ${range} hari terakhir.`}
            />
          ) : (
            <SugarChart records={sugar} />
          )}
        </Panel>
      </div>

      <Panel
        title="Keluhan"
        subtitle={`${complaints.length} keluhan dalam ${range} hari terakhir`}
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {complaints.length === 0 ? (
          <EmptyState
            icon={MessageCircle}
            title="Belum ada keluhan"
            message="Keluhan yang dicatat pasien akan muncul di sini beserta tanggalnya."
          />
        ) : (
          <ul className="divide-y divide-line/70">
            {complaints.slice(0, 10).map((complaint) => (
              <li key={complaint.id} className="flex items-start gap-3 px-3 py-3">
                <span className="mt-1 size-2 shrink-0 rounded-full bg-info" />
                <div className="min-w-0 flex-1">
                  <p className="text-[13.5px] leading-snug font-semibold">{complaint.note || "Tanpa catatan"}</p>
                  <p className="mt-0.5 text-[12.5px] text-muted">{instantWhenLabel(complaint.time, summary.now)}</p>
                </div>
              </li>
            ))}
          </ul>
        )}
      </Panel>

      <Panel
        title="Riwayat catatan"
        subtitle={`${records.length} catatan mentah, klik judul kolom untuk mengurutkan`}
        bodyClassName="@container px-2 pt-2.5 pb-2"
      >
        {records.length === 0 ? (
          <EmptyState
            icon={HeartPulse}
            title="Belum ada catatan"
            message={`Tidak ada catatan kesehatan dalam ${range} hari terakhir.`}
          />
        ) : (
          <div>
            <div
              className={cn(
                "mx-1 mb-1 hidden gap-x-3 rounded-[10px] bg-sheet px-2.5 py-[9px] text-[11px] font-bold tracking-[0.07em] text-faint @min-[620px]:grid",
                COLUMNS,
              )}
            >
              <SortHeader label="WAKTU" active={sort.key === "time"} ascending={sort.ascending} onClick={() => toggleSort("time")} />
              <SortHeader label="JENIS" active={sort.key === "type"} ascending={sort.ascending} onClick={() => toggleSort("type")} />
              <span>NILAI</span>
              <span>CATATAN</span>
            </div>
            <ul className="divide-y divide-line/70">
              {sorted.map((record) => {
                const style = recordLevelStyle(record);
                const type = recordTypeStyle(record.type);
                return (
                  <li key={record.id}>
                    <div className={cn("hidden items-center gap-x-3 px-3.5 py-2.5 @min-[620px]:grid", COLUMNS)}>
                      <span className="truncate text-[12.5px] text-ink-soft tabular">{formatInstantDateTime(record.time)}</span>
                      <span className="flex min-w-0 items-center gap-1.5 text-[13px]">
                        <type.icon className="size-4 shrink-0 text-muted" />
                        <span className="truncate">{type.label}</span>
                      </span>
                      <span className="min-w-0 truncate">
                        {record.type === "keluhan" ? (
                          <span className="text-[12.5px] text-muted">—</span>
                        ) : (
                          <span className="text-[13.5px] font-bold tabular">
                            {recordValue(record)}
                            <span className="ml-1 text-[11.5px] font-semibold text-muted">{recordUnit(record.type)}</span>
                          </span>
                        )}
                      </span>
                      <span className="flex min-w-0 items-center gap-2">
                        {record.type === "keluhan" ? (
                          <span className="truncate text-[12.5px] text-ink-soft">{record.note || "—"}</span>
                        ) : (
                          <Pill tone={style.tone}>{style.label}</Pill>
                        )}
                      </span>
                    </div>

                    <div className="flex items-start gap-3 px-3 py-2.5 @min-[620px]:hidden">
                      <type.icon className="mt-0.5 size-4 shrink-0 text-muted" />
                      <div className="min-w-0 flex-1">
                        <p className="truncate text-[13px] font-bold">
                          {type.label}
                          {record.type !== "keluhan" ? ` · ${recordValue(record)} ${recordUnit(record.type)}` : ""}
                        </p>
                        <p className="truncate text-[12.5px] text-muted">
                          {formatInstantDateTime(record.time)}
                          {record.type === "keluhan" && record.note ? ` · ${record.note}` : ""}
                        </p>
                      </div>
                      {record.type !== "keluhan" && <Pill tone={style.tone}>{style.label}</Pill>}
                    </div>
                  </li>
                );
              })}
            </ul>
          </div>
        )}
      </Panel>
    </div>
  );
}

function SortHeader({
  label,
  active,
  ascending,
  onClick,
}: {
  label: string;
  active: boolean;
  ascending: boolean;
  onClick: () => void;
}) {
  const Icon = ascending ? ArrowUp : ArrowDown;
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={`Urutkan menurut ${label.toLowerCase()}`}
      className={cn(
        "inline-flex items-center gap-1 rounded text-left text-[11px] font-bold tracking-[0.07em] uppercase transition-colors",
        active ? "text-ink" : "text-faint hover:text-ink-soft",
      )}
    >
      {label}
      <Icon className={cn("size-3", !active && "opacity-0")} />
    </button>
  );
}
