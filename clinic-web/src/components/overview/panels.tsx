"use client";

import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import {
  AlarmClockOff,
  CalendarCheck,
  CalendarX,
  ChevronRight,
  Clock,
  Droplet,
  HeartPulse,
  Hospital,
  Info,
  MessageCircle,
  TrendingDown,
  UserPlus,
} from "lucide-react";
import type { ReactNode } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import { Avatar, buttonClass, cn, EmptyState, IconTile, Panel, PanelLink, Pill, type Tone } from "@/components/ui";
import type { OverviewSummary } from "@/lib/clinic/overview";
import {
  isApproved,
  recordLevel,
  recordUnit,
  recordValue,
  type ClinicPatient,
  type ControlVisit,
  type HealthRecord,
} from "@/lib/clinic/types";
import { daysBetween, daysUntilLabel, formatShortDate, formatTime, shortDay, shortMonth, whenLabel } from "@/lib/format";
import { recordLevelStyle, recordTypeStyle } from "./record-style";

/** Baris yang bisa diklik jika ada tujuannya. */
function RowLink({ href, className, children }: { href?: string; className: string; children: ReactNode }) {
  const base = cn("rounded-[10px] transition-colors", href && "hover:bg-ink/[0.035]", className);
  return href ? (
    <Link href={href} className={base}>
      {children}
    </Link>
  ) : (
    <div className={base}>{children}</div>
  );
}

const patientHref = (patient: ClinicPatient | undefined) =>
  patient && isApproved(patient) ? `/pasien/${encodeURIComponent(patient.id)}` : undefined;

// ---------------------------------------------------------------------------
// Catatan kesehatan terbaru
// ---------------------------------------------------------------------------

/** Lebar relatif kolom tabel: pasien, jenis, nilai, status, waktu. */
const COLUMNS = "grid-cols-[5fr_3fr_3.6fr_2.8fr_3.8fr]";

export function RecentRecordsPanel({ summary, className }: { summary: OverviewSummary; className?: string }) {
  const { overview } = useClinic();
  const recent = overview.data.records.slice(0, 6);

  return (
    <Panel
      title="Catatan kesehatan terbaru"
      subtitle="Dicatat pasien dari aplikasi HP dalam 7 hari terakhir"
      className={className}
      bodyClassName="@container"
    >
      {recent.length === 0 ? (
        <EmptyState
          icon={HeartPulse}
          title="Belum ada catatan minggu ini"
          message="Tensi, gula darah, dan keluhan yang dicatat pasien akan muncul di sini."
        />
      ) : (
        <div>
          <div
            className={cn(
              "mx-1 mt-1.5 mb-1 hidden gap-x-3 rounded-[10px] bg-sheet px-2.5 py-[9px] text-[11px] font-bold tracking-[0.07em] text-faint @min-[584px]:grid",
              COLUMNS,
            )}
          >
            <span>PASIEN</span>
            <span>JENIS</span>
            <span>NILAI</span>
            <span>STATUS</span>
            <span className="text-right">WAKTU</span>
          </div>
          <ul>
            {recent.map((record) => (
              <li key={record.id}>
                <RecordRow record={record} patient={summary.patientById(record.patientId)} now={summary.now} />
              </li>
            ))}
          </ul>
        </div>
      )}
    </Panel>
  );
}

function RecordValue({ record, className }: { record: HealthRecord; className?: string }) {
  if (record.type === "keluhan") {
    return <span className={cn("truncate text-[13px] text-ink-soft", className)}>{record.note}</span>;
  }
  return (
    <span className={cn("truncate tabular", className)}>
      <span className="text-sm font-extrabold">{recordValue(record)}</span>
      <span className="text-xs text-muted"> {recordUnit(record.type)}</span>
    </span>
  );
}

function RecordRow({ record, patient, now }: { record: HealthRecord; patient?: ClinicPatient; now: Date }) {
  const name = patient?.name ?? "Pasien";
  const type = recordTypeStyle(record.type);
  const level = recordLevelStyle(record);
  const href = patientHref(patient);
  const TypeIcon = type.icon;

  return (
    <>
      {/* Panel lebar: satu baris tabel. */}
      <RowLink href={href} className={cn("hidden items-center gap-x-3 px-3.5 py-2.5 @min-[584px]:grid", COLUMNS)}>
        <span className="flex min-w-0 items-center gap-2.5">
          <Avatar name={name} size={30} />
          <span className="truncate text-[13.5px] font-bold">{name}</span>
        </span>
        <span className="flex min-w-0 items-center gap-1.5 text-[13px] text-ink-soft">
          <TypeIcon className={cn("size-4 shrink-0", toneIcon(type.tone))} />
          <span className="truncate">{type.label}</span>
        </span>
        <RecordValue record={record} />
        <span className="flex min-w-0">
          <Pill tone={level.tone}>{level.label}</Pill>
        </span>
        <span className="truncate text-right text-[12.5px] text-muted tabular">{whenLabel(record.time, now)}</span>
      </RowLink>

      {/* Panel sempit: dua baris per catatan. */}
      <RowLink href={href} className="flex items-center gap-3 px-3 py-2.5 @min-[584px]:hidden">
        <Avatar name={name} size={34} />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-[13.5px] font-bold">{name}</span>
          <span className="block truncate text-[12.5px] text-muted">
            {type.label} · {whenLabel(record.time, now)}
          </span>
        </span>
        <span className="flex max-w-[45%] min-w-0 flex-col items-end gap-1">
          {record.type !== "keluhan" && <RecordValue record={record} />}
          <Pill tone={level.tone}>{level.label}</Pill>
        </span>
      </RowLink>
    </>
  );
}

const ICON_TONES: Record<Tone, string> = {
  primary: "text-primary",
  ok: "text-ok",
  warn: "text-warn",
  danger: "text-danger",
  info: "text-info",
  magenta: "text-magenta",
  muted: "text-muted",
};
const toneIcon = (tone: Tone) => ICON_TONES[tone];

// ---------------------------------------------------------------------------
// Agenda kontrol
// ---------------------------------------------------------------------------

export function AgendaPanel({ summary, className }: { summary: OverviewSummary; className?: string }) {
  const { clinic } = useClinic();
  const upcoming = summary.upcomingVisits.slice(0, 5);

  return (
    <Panel
      title="Agenda kontrol"
      subtitle="Jadwal terdekat semua pasien"
      action={<PanelLink href="/jadwal-kontrol">Lihat agenda</PanelLink>}
      className={className}
    >
      {upcoming.length === 0 ? (
        <EmptyState
          icon={CalendarCheck}
          title="Belum ada jadwal kontrol"
          message="Jadwal yang dibuat pasien atau klinik akan muncul di sini."
        />
      ) : (
        <ul>
          {upcoming.map((visit) => (
            <li key={visit.id}>
              <VisitRow
                visit={visit}
                patient={summary.patientById(visit.patientId)}
                fromThisClinic={visit.clinicId === clinic.id}
                now={summary.now}
              />
            </li>
          ))}
        </ul>
      )}
    </Panel>
  );
}

function VisitRow({
  visit,
  patient,
  fromThisClinic,
  now,
}: {
  visit: ControlVisit;
  patient?: ClinicPatient;
  fromThisClinic: boolean;
  now: Date;
}) {
  const days = daysBetween(now, visit.date);
  const dueTone: Tone = days === 0 ? "primary" : days === 1 ? "info" : "muted";
  const details = [formatTime(visit.date), visit.place, visit.doctor].filter(Boolean).join(" · ");

  return (
    <RowLink href={patientHref(patient)} className="flex items-center gap-3.5 rounded-xl p-2.5">
      <span className="flex w-[50px] shrink-0 flex-col items-center rounded-xl border border-line bg-sheet py-[7px] leading-tight">
        <span className="text-[10px] font-bold tracking-[0.06em] text-muted uppercase">{shortDay(visit.date)}</span>
        <span className="text-lg font-extrabold tabular">{visit.date.getDate()}</span>
        <span className="text-[10.5px] font-semibold text-muted">{shortMonth(visit.date)}</span>
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[13.5px] font-bold">{patient?.name ?? "Pasien"}</span>
        <span className="mt-0.5 block truncate text-[12.5px] text-muted">{details}</span>
        {fromThisClinic && (
          <span className="mt-1 flex items-center gap-1 text-[11.5px] font-bold text-primary">
            <Hospital className="size-3 shrink-0" />
            <span className="truncate">Dijadwalkan klinik ini</span>
          </span>
        )}
      </span>
      <Pill tone={dueTone} className="shrink-0">
        {daysUntilLabel(days)}
      </Pill>
    </RowLink>
  );
}

// ---------------------------------------------------------------------------
// Perlu ditindaklanjuti (placeholder K3)
// ---------------------------------------------------------------------------

const RULES: { icon: LucideIcon; title: string; text: string; tone: Tone }[] = [
  { icon: TrendingDown, title: "Kepatuhan rendah", text: "Kepatuhan minum obat 7 hari di bawah 80%", tone: "warn" },
  {
    icon: AlarmClockOff,
    title: "Dosis terlewat",
    text: "Tidak dijawab sampai 1 jam, atau 2 kali berturut-turut",
    tone: "danger",
  },
  { icon: HeartPulse, title: "Tensi di luar batas", text: "Tinggi mulai 140/90, rendah di bawah 90/60", tone: "danger" },
  { icon: Droplet, title: "Gula darah", text: "Tinggi mulai 200, rendah di bawah 70 mg/dL", tone: "magenta" },
  { icon: MessageCircle, title: "Keluhan baru", text: "Ada keluhan yang dicatat dalam 3 hari terakhir", tone: "info" },
  {
    icon: CalendarX,
    title: "Kontrol belum dikonfirmasi",
    text: "Tanggal kontrol lewat, belum ditandai selesai",
    tone: "primary",
  },
];

/** Pratinjau aturan peringatan K3. Daftar pasiennya dikerjakan di tahap 4. */
export function FollowUpPreview({ className }: { className?: string }) {
  return (
    <Panel
      title="Perlu ditindaklanjuti"
      badge={
        <Pill tone="primary" icon={Clock}>
          Segera hadir
        </Pill>
      }
      subtitle="Pasien yang memicu peringatan di bawah ini akan tampil di sini, diurutkan dari yang paling mendesak."
      className={className}
      bodyClassName="@container px-5 pt-4 pb-5"
    >
      <ul className="grid gap-3 @min-[360px]:grid-cols-2 @min-[560px]:grid-cols-3">
        {RULES.map((rule) => (
          <li key={rule.title} className="rounded-xl border border-line bg-sheet p-3.5">
            <IconTile icon={rule.icon} tone={rule.tone} size={32} />
            <p className="mt-3 text-[13.5px] font-bold">{rule.title}</p>
            <p className="mt-1 text-[12.5px] leading-snug text-muted">{rule.text}</p>
          </li>
        ))}
      </ul>
      <p className="mt-4 flex gap-2 text-[12.5px] leading-snug text-muted">
        <Info className="mt-px size-4 shrink-0" />
        Batas tensi dan gula darah sama dengan aplikasi HP, sehingga pasien, keluarga, dan klinik melihat penilaian
        yang sama.
      </p>
    </Panel>
  );
}

// ---------------------------------------------------------------------------
// Pasien klinik
// ---------------------------------------------------------------------------

const SHOWN = 6;

export function PatientsPanel({ summary, className }: { summary: OverviewSummary; className?: string }) {
  const { overview } = useClinic();
  const patients = overview.data.patients;

  return (
    <Panel
      title="Pasien klinik"
      subtitle={`${summary.approvedPatients.length} disetujui · ${summary.pendingPatients.length} menunggu persetujuan`}
      action={<PanelLink href="/pasien">Kelola</PanelLink>}
      className={className}
    >
      {patients.length === 0 ? (
        <EmptyState
          icon={UserPlus}
          title="Belum ada pasien"
          message="Tambahkan pasien dengan kode undangan 6 huruf dari aplikasinya."
          action={
            <Link href="/pasien" className={buttonClass("outline", "sm")}>
              Tambah pasien
            </Link>
          }
        />
      ) : (
        <>
          <ul>
            {patients.slice(0, SHOWN).map((patient) => (
              <li key={patient.id}>
                <PatientRow patient={patient} lastTensi={summary.latestOf(patient.id, "tensi")} now={summary.now} />
              </li>
            ))}
          </ul>
          {patients.length > SHOWN && (
            <p className="px-3 pt-2 pb-1 text-[12.5px] text-muted">+{patients.length - SHOWN} pasien lainnya</p>
          )}
        </>
      )}
    </Panel>
  );
}

function PatientRow({ patient, lastTensi, now }: { patient: ClinicPatient; lastTensi?: HealthRecord; now: Date }) {
  const chevron = <ChevronRight className="size-5 shrink-0 text-faint" />;
  let subtitle: string;
  let trailing: ReactNode = chevron;

  if (!isApproved(patient)) {
    subtitle = `Diminta ${formatShortDate(patient.requestedAt)}`;
    trailing = (
      <Pill tone="warn" dot>
        Menunggu
      </Pill>
    );
  } else if (!lastTensi) {
    subtitle = "Belum ada catatan tensi minggu ini";
  } else {
    subtitle = `Tensi ${recordValue(lastTensi)} · ${whenLabel(lastTensi.time, now)}`;
    if (recordLevel(lastTensi) !== "normal") {
      const level = recordLevelStyle(lastTensi);
      trailing = <Pill tone={level.tone}>{level.label}</Pill>;
    }
  }

  return (
    <RowLink href={patientHref(patient)} className="flex items-center gap-3 rounded-xl px-3 py-[9px]">
      <Avatar name={patient.name} size={36} />
      <span className="min-w-0 flex-1">
        <span className="block truncate text-[13.5px] font-bold">{patient.name}</span>
        <span className="mt-0.5 block truncate text-[12.5px] text-muted tabular">{subtitle}</span>
      </span>
      {trailing}
    </RowLink>
  );
}
