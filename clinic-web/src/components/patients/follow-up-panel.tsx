"use client";

import Link from "next/link";
import { ChevronDown, ChevronRight, Info, ShieldCheck } from "lucide-react";
import { Avatar, cn, EmptyState, IconTile, Panel, PanelLink, Pill } from "@/components/ui";
import { followUpRows, type PatientRow } from "@/lib/clinic/patient-list";
import { ALERT_RULES, ALERT_STYLE } from "./alert-style";
import { AlertPills } from "./patient-cells";
import { usePatientRows } from "./use-patient-rows";

const SHOWN = 5;

/**
 * Daftar "Perlu ditindaklanjuti" di beranda (fitur K3): pasien yang memicu
 * peringatan, diurutkan dari yang paling mendesak. Ikut berubah sendiri saat
 * pasien mencatat dari HP (Realtime).
 */
export function FollowUpPanel({ className }: { className?: string }) {
  const rows = usePatientRows() ?? [];
  const list = followUpRows(rows);
  const more = list.length - SHOWN;

  return (
    <Panel
      title="Perlu ditindaklanjuti"
      badge={
        list.length > 0 && (
          <Pill tone="danger" dot>
            {list.length} pasien
          </Pill>
        )
      }
      subtitle="Pasien yang memicu peringatan, paling mendesak di atas"
      action={list.length > 0 && <PanelLink href="/pasien?filter=peringatan">Lihat semua</PanelLink>}
      className={className}
      bodyClassName="@container flex flex-col"
    >
      {list.length === 0 ? (
        <EmptyState
          icon={ShieldCheck}
          title="Tidak ada yang perlu ditindaklanjuti"
          message="Tensi, gula darah, minum obat, keluhan, dan jadwal kontrol semua pasien masih dalam batas."
        />
      ) : (
        <ul className="flex-1">
          {list.slice(0, SHOWN).map((row) => (
            <li key={row.patient.id}>
              <FollowUpRow row={row} />
            </li>
          ))}
          {more > 0 && (
            <li>
              <Link
                href="/pasien?filter=peringatan"
                className="mx-1 mt-1 flex h-9 items-center rounded-lg px-2.5 text-[12.5px] font-bold text-muted hover:bg-ink/[0.035] hover:text-ink"
              >
                +{more} pasien lainnya
              </Link>
            </li>
          )}
        </ul>
      )}
      <Rules />
    </Panel>
  );
}

function FollowUpRow({ row }: { row: PatientRow }) {
  const [top] = row.alerts;
  const style = ALERT_STYLE[top.kind];
  return (
    <Link
      href={`/pasien/${encodeURIComponent(row.patient.id)}`}
      className="group flex items-start gap-3 rounded-xl px-3 py-2.5 transition-colors hover:bg-ink/[0.035]"
    >
      <span className="relative mt-0.5">
        <Avatar name={row.patient.name} size={38} />
        <span className="absolute -right-1.5 -bottom-1 flex rounded-[6px] bg-white ring-2 ring-white">
          <IconTile icon={style.icon} tone={style.tone} size={18} />
        </span>
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[13.5px] font-bold">{row.patient.name}</span>
        <span className="mt-0.5 block truncate text-[12.5px] text-muted">
          <span className={cn("font-semibold", top.weight >= 4 ? "text-danger-ink" : "text-ink-soft")}>{top.title}</span>
          {" · "}
          {top.detail}
        </span>
        <span className="mt-1.5 flex">
          <AlertPills alerts={row.alerts} max={3} />
        </span>
      </span>
      <ChevronRight className="mt-2.5 size-5 shrink-0 text-faint transition-transform group-hover:translate-x-0.5" />
    </Link>
  );
}

/** Aturan peringatan, bisa dibuka untuk dibaca petugas. */
function Rules() {
  return (
    <details className="group mx-3 mt-2 mb-1 border-t border-line pt-1">
      <summary className="flex h-9 cursor-pointer list-none items-center gap-1.5 rounded-lg text-[12.5px] font-bold text-muted hover:text-ink [&::-webkit-details-marker]:hidden">
        <Info className="size-4" />
        Aturan peringatan
        <ChevronDown className="size-4 transition-transform group-open:rotate-180" />
      </summary>
      <ul className="grid gap-2 pt-1 pb-2 @min-[560px]:grid-cols-2">
        {ALERT_RULES.map((rule) => {
          const style = ALERT_STYLE[rule.kind];
          return (
            <li key={rule.kind} className="flex gap-2.5 rounded-xl border border-line bg-sheet p-2.5">
              <IconTile icon={style.icon} tone={style.tone} size={28} />
              <span className="min-w-0">
                <span className="block text-[12.5px] font-bold">{rule.title}</span>
                <span className="block text-xs leading-snug text-muted">{rule.text}</span>
              </span>
            </li>
          );
        })}
      </ul>
      <p className="pb-2 text-xs leading-snug text-muted">
        Batas tensi, gula darah, dan dosis terlewat sama dengan aplikasi HP. Peringatan hanya alat bantu, bukan diagnosis.
      </p>
    </details>
  );
}
