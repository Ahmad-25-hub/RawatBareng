"use client";

import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
  ArrowDown,
  ArrowUp,
  ChevronsUpDown,
  CloudOff,
  Hourglass,
  RotateCw,
  Search,
  SearchX,
  Unlink,
  UserPlus,
  X,
} from "lucide-react";
import { useEffect, useState, type ReactNode } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import { Avatar, buttonClass, Card, cn, EmptyState, iconButtonClass, PageContainer, PageHeader, Pill, Skeleton } from "@/components/ui";
import {
  DEFAULT_SORT,
  defaultDirection,
  isPatientFilter,
  isSortKey,
  matchesFilter,
  matchesQuery,
  PATIENT_FILTERS,
  SORT_OPTIONS,
  sortRows,
  type PatientFilter,
  type PatientRow,
  type SortDirection,
  type SortKey,
} from "@/lib/clinic/patient-list";
import type { ClinicPatient } from "@/lib/clinic/types";
import { formatShortDate } from "@/lib/format";
import { AddPatientDialog } from "./add-patient-dialog";
import { AdherenceCell, AlertPills, MissedCell, TensiCell, VisitCell } from "./patient-cells";
import { UnlinkDialog } from "./unlink-dialog";
import { usePatientRows } from "./use-patient-rows";

// Halaman Pasien: daftar pasien klinik (K2) serta tambah dan lepas pasien (K6).
//
// Filter dan urutan disimpan di alamat (?filter=peringatan&urut=kepatuhan),
// jadi beranda bisa menautkan langsung ke "Perlu ditindaklanjuti" dan alamat
// bisa dibagikan ke rekan. Alamat diubah dengan history.replaceState, tanpa
// memuat ulang halaman dari server.
//
// Tabel tampil penuh jika lebar isi kartu minimal 960 px (@min-[960px]);
// lebih sempit, setiap pasien tampil sebagai kartu.

/** Mengubah alamat tanpa memuat ulang halaman. null menghapus parameternya. */
function updateUrl(changes: Record<string, string | null>) {
  const next = new URLSearchParams(window.location.search);
  for (const [key, value] of Object.entries(changes)) {
    if (value === null) next.delete(key);
    else next.set(key, value);
  }
  const query = next.toString();
  window.history.replaceState(null, "", query ? `?${query}` : window.location.pathname);
}

function useListParams() {
  const params = useSearchParams();
  const filterParam = params.get("filter");
  const sortParam = params.get("urut");
  const directionParam = params.get("arah");
  const filter: PatientFilter = isPatientFilter(filterParam) ? filterParam : "semua";
  const sort: SortKey = isSortKey(sortParam) ? sortParam : DEFAULT_SORT;
  const direction: SortDirection =
    directionParam === "naik" || directionParam === "turun" ? directionParam : defaultDirection(sort);

  return {
    filter,
    sort,
    direction,
    /** ?tambah=1 dari tombol "Tambah pasien" di beranda. */
    wantsAdd: params.get("tambah") === "1",
    setFilter: (value: PatientFilter) => updateUrl({ filter: value === "semua" ? null : value }),
    setSort: (key: SortKey, dir: SortDirection) =>
      updateUrl({ urut: key === DEFAULT_SORT ? null : key, arah: dir === defaultDirection(key) ? null : dir }),
  };
}

export function PatientsPage() {
  const { overview, refresh, now } = useClinic();
  const rows = usePatientRows();
  const list = useListParams();
  const [adding, setAdding] = useState(list.wantsAdd);
  const [unlinking, setUnlinking] = useState<ClinicPatient | null>(null);

  // Tanda ?tambah=1 cukup dipakai sekali; dihapus supaya muat ulang tidak membuka dialog lagi.
  const { wantsAdd } = list;
  useEffect(() => {
    if (wantsAdd) updateUrl({ tambah: null });
  }, [wantsAdd]);

  const approved = rows?.filter((row) => row.approved).length ?? 0;
  const pending = (rows?.length ?? 0) - approved;

  return (
    <PageContainer>
      <PageHeader
        title="Pasien"
        description={
          rows
            ? `${approved} pasien dipantau · ${pending} menunggu persetujuan`
            : "Semua pasien klinik beserta kepatuhan, tensi terakhir, dan kontrol berikutnya."
        }
        actions={
          <button type="button" onClick={() => setAdding(true)} className={buttonClass("primary")}>
            <UserPlus className="size-[18px]" />
            Tambah pasien
          </button>
        }
      />

      <div className="mt-6">
        {overview.updatedAt && rows && now ? (
          <PatientDirectory
            rows={rows}
            now={now}
            list={list}
            onAdd={() => setAdding(true)}
            onUnlink={setUnlinking}
          />
        ) : overview.error ? (
          <Card className="p-8">
            <EmptyState
              icon={CloudOff}
              title="Data belum bisa dimuat"
              message={overview.error}
              action={
                <button type="button" onClick={refresh} disabled={overview.loading} className={buttonClass("primary")}>
                  <RotateCw className={cn("size-[18px]", overview.loading && "animate-spin")} />
                  Coba lagi
                </button>
              }
            />
          </Card>
        ) : (
          <DirectorySkeleton />
        )}
      </div>

      <AddPatientDialog open={adding} onClose={() => setAdding(false)} />
      <UnlinkDialog patient={unlinking} onClose={() => setUnlinking(null)} />
    </PageContainer>
  );
}

// ---------------------------------------------------------------------------
// Daftar pasien
// ---------------------------------------------------------------------------

function PatientDirectory({
  rows,
  now,
  list,
  onAdd,
  onUnlink,
}: {
  rows: PatientRow[];
  now: Date;
  list: ReturnType<typeof useListParams>;
  onAdd: () => void;
  onUnlink: (patient: ClinicPatient) => void;
}) {
  const [query, setQuery] = useState("");
  const { filter, sort, direction } = list;

  const counts: Record<PatientFilter, number> = {
    semua: rows.length,
    peringatan: rows.filter((row) => matchesFilter(row, "peringatan")).length,
    menunggu: rows.filter((row) => matchesFilter(row, "menunggu")).length,
  };
  const visible = sortRows(
    rows.filter((row) => matchesFilter(row, filter) && matchesQuery(row, query)),
    sort,
    direction,
  );

  function sortBy(key: SortKey) {
    if (key === sort) list.setSort(key, direction === "naik" ? "turun" : "naik");
    else list.setSort(key, defaultDirection(key));
  }

  if (rows.length === 0) {
    return (
      <Card className="p-8">
        <EmptyState
          icon={UserPlus}
          title="Belum ada pasien"
          message="Tambahkan pasien dengan kode undangan 6 huruf dari aplikasinya. Data pasien tampil setelah pasien menyetujui."
          action={
            <button type="button" onClick={onAdd} className={buttonClass("primary")}>
              <UserPlus className="size-[18px]" />
              Tambah pasien
            </button>
          }
        />
      </Card>
    );
  }

  const header = (label: string, key: SortKey, className?: string) => (
    <SortHeader label={label} sortKey={key} sort={sort} direction={direction} onSort={sortBy} className={className} />
  );

  return (
    <Card className="@container overflow-hidden">
      <div className="flex flex-wrap items-center gap-3 border-b border-line p-4">
        <label className="relative min-w-[220px] flex-1 basis-[260px]">
          <span className="sr-only">Cari pasien</span>
          <Search className="pointer-events-none absolute top-1/2 left-3.5 size-[18px] -translate-y-1/2 text-muted" />
          <input
            type="search"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Cari nama atau email pasien"
            className="h-11 w-full rounded-xl border border-line-strong bg-white pr-10 pl-10 text-sm font-semibold text-ink shadow-card transition-[border-color,box-shadow] placeholder:font-medium placeholder:text-faint hover:border-faint focus:border-primary focus:shadow-[0_0_0_4px_rgb(124_92_252/0.12)] focus-visible:outline-none [&::-webkit-search-cancel-button]:hidden"
          />
          {query && (
            <button
              type="button"
              onClick={() => setQuery("")}
              aria-label="Hapus pencarian"
              className={iconButtonClass("absolute top-1/2 right-1 size-8 -translate-y-1/2")}
            >
              <X className="size-4" />
            </button>
          )}
        </label>

        <div role="group" aria-label="Tampilkan" className="flex flex-wrap gap-1.5">
          {PATIENT_FILTERS.map(({ value, label }) => {
            const active = value === filter;
            return (
              <button
                key={value}
                type="button"
                aria-pressed={active}
                onClick={() => list.setFilter(value)}
                className={cn(
                  "inline-flex h-9 items-center gap-2 rounded-lg border px-3 text-[13px] font-bold transition-colors",
                  active
                    ? "border-primary/25 bg-primary-soft text-primary"
                    : "border-line bg-white text-ink-soft hover:bg-sheet",
                )}
              >
                {label}
                <span
                  className={cn(
                    "min-w-[20px] rounded-full px-1.5 text-center text-[11px] leading-[18px] tabular",
                    active ? "bg-primary text-white" : "bg-ghost text-muted",
                    value === "peringatan" && counts.peringatan > 0 && !active && "bg-danger/10 text-danger",
                  )}
                >
                  {counts[value]}
                </span>
              </button>
            );
          })}
        </div>

        <label className="flex items-center gap-2 @min-[960px]:hidden">
          <span className="text-[13px] font-semibold text-muted">Urutkan</span>
          <select
            value={sort}
            onChange={(event) => {
              const key = event.target.value as SortKey;
              list.setSort(key, defaultDirection(key));
            }}
            className="h-9 rounded-lg border border-line-strong bg-white px-2.5 text-[13px] font-bold text-ink"
          >
            {SORT_OPTIONS.map((option) => (
              <option key={option.value} value={option.value}>
                {option.label}
              </option>
            ))}
          </select>
        </label>
      </div>

      {visible.length === 0 ? (
        <EmptyState
          icon={SearchX}
          title="Tidak ada pasien yang cocok"
          message={
            filter === "peringatan" && !query
              ? "Tidak ada pasien yang memicu peringatan saat ini."
              : "Coba kata lain, atau tampilkan semua pasien."
          }
          action={
            <button
              type="button"
              onClick={() => {
                setQuery("");
                list.setFilter("semua");
              }}
              className={buttonClass("outline", "sm")}
            >
              Tampilkan semua pasien
            </button>
          }
        />
      ) : (
        <>
          <table className="hidden w-full table-fixed border-collapse @min-[960px]:table">
            <caption className="sr-only">Daftar pasien klinik</caption>
            <colgroup>
              <col className="w-[24%]" />
              <col className="w-[13%]" />
              <col className="w-[12%]" />
              <col className="w-[14%]" />
              <col className="w-[16%]" />
              <col className="w-[17%]" />
              <col className="w-[56px]" />
            </colgroup>
            <thead>
              <tr className="border-b border-line bg-sheet">
                {header("Pasien", "nama", "pl-5")}
                {header("Kepatuhan 7 hari", "kepatuhan")}
                {header("Terlewat hari ini", "terlewat")}
                {header("Tensi terakhir", "tensi")}
                {header("Kontrol berikutnya", "kontrol")}
                {header("Peringatan", "peringatan")}
                <th scope="col">
                  <span className="sr-only">Aksi</span>
                </th>
              </tr>
            </thead>
            <tbody className="divide-y divide-line">
              {visible.map((row) => (
                <TableRow key={row.patient.id} row={row} now={now} onUnlink={onUnlink} />
              ))}
            </tbody>
          </table>

          <ul className="divide-y divide-line @min-[960px]:hidden">
            {visible.map((row) => (
              <li key={row.patient.id}>
                <PatientCard row={row} now={now} onUnlink={onUnlink} />
              </li>
            ))}
          </ul>
        </>
      )}

      <p className="border-t border-line bg-sheet px-5 py-3 text-[12.5px] leading-relaxed text-muted">
        Menampilkan {visible.length} dari {rows.length} pasien. Kepatuhan dihitung dari dosis yang jamnya sudah lewat
        dalam 7 hari terakhir; dosis yang tidak dijawab sampai 1 jam dianggap terlewat, sama dengan aplikasi HP.
      </p>
    </Card>
  );
}

function SortHeader({
  label,
  sortKey,
  sort,
  direction,
  onSort,
  className,
}: {
  label: string;
  sortKey: SortKey;
  sort: SortKey;
  direction: SortDirection;
  onSort: (key: SortKey) => void;
  className?: string;
}) {
  const active = sort === sortKey;
  const Icon = !active ? ChevronsUpDown : direction === "naik" ? ArrowUp : ArrowDown;
  return (
    <th
      scope="col"
      aria-sort={active ? (direction === "naik" ? "ascending" : "descending") : "none"}
      className={cn("px-3 py-2 text-left align-bottom", className)}
    >
      <button
        type="button"
        onClick={() => onSort(sortKey)}
        className={cn(
          "-ml-1.5 inline-flex max-w-full items-center gap-1 rounded-md px-1.5 py-1 text-left text-[11px] leading-tight font-bold tracking-[0.06em] uppercase transition-colors hover:bg-ink/[0.04] hover:text-ink",
          active ? "text-ink" : "text-faint",
        )}
      >
        <span>{label}</span>
        <Icon className={cn("size-3.5 shrink-0", active ? "text-primary" : "text-faint")} />
      </button>
    </th>
  );
}

const detailHref = (patient: ClinicPatient) => `/pasien/${encodeURIComponent(patient.id)}`;

function PatientName({ row, size }: { row: PatientRow; size: number }) {
  const { patient } = row;
  const subtitle = row.approved ? patient.email : `Diminta ${formatShortDate(patient.requestedAt)}`;
  return (
    <span className="flex min-w-0 items-center gap-3">
      <Avatar name={patient.name} size={size} className={cn(!row.approved && "opacity-55")} />
      <span className="min-w-0">
        {row.approved ? (
          <Link
            href={detailHref(patient)}
            className="block truncate text-[14px] font-bold text-ink decoration-primary/40 underline-offset-2 hover:text-primary hover:underline"
          >
            {patient.name}
          </Link>
        ) : (
          <span className="block truncate text-[14px] font-bold text-ink-soft">{patient.name}</span>
        )}
        <span className="block truncate text-[12.5px] text-muted">{subtitle}</span>
      </span>
    </span>
  );
}

function UnlinkButton({ row, onUnlink }: { row: PatientRow; onUnlink: (patient: ClinicPatient) => void }) {
  const label = row.approved ? `Lepas tautan ${row.patient.name}` : `Batalkan permintaan ke ${row.patient.name}`;
  const Icon = row.approved ? Unlink : X;
  return (
    <button
      type="button"
      onClick={() => onUnlink(row.patient)}
      aria-label={label}
      title={row.approved ? "Lepas tautan" : "Batalkan permintaan"}
      className={iconButtonClass("hover:bg-danger/[0.08] hover:text-danger")}
    >
      <Icon className="size-[18px]" />
    </button>
  );
}

const PENDING_NOTE = "Data tampil setelah pasien menyetujui klinik dari aplikasinya.";

function TableRow({ row, now, onUnlink }: { row: PatientRow; now: Date; onUnlink: (patient: ClinicPatient) => void }) {
  const cell = "px-3 py-3 align-middle";
  return (
    <tr className="transition-colors hover:bg-sheet/70">
      <td className={cn(cell, "pl-5")}>
        <PatientName row={row} size={36} />
      </td>
      {row.approved ? (
        <>
          <td className={cell}>
            <AdherenceCell row={row} />
          </td>
          <td className={cell}>
            <MissedCell row={row} />
          </td>
          <td className={cell}>
            <TensiCell row={row} now={now} />
          </td>
          <td className={cell}>
            <VisitCell row={row} now={now} />
          </td>
          <td className={cell}>
            <AlertPills alerts={row.alerts} />
          </td>
        </>
      ) : (
        <>
          <td colSpan={4} className={cn(cell, "text-[13px] text-muted")}>
            <span className="flex items-center gap-2">
              <Hourglass className="size-4 shrink-0 text-warn" />
              {PENDING_NOTE}
            </span>
          </td>
          <td className={cell}>
            <Pill tone="warn" dot>
              Menunggu persetujuan
            </Pill>
          </td>
        </>
      )}
      <td className={cn(cell, "pr-3 text-right")}>
        <UnlinkButton row={row} onUnlink={onUnlink} />
      </td>
    </tr>
  );
}

function Stat({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="min-w-0">
      <dt className="mb-1 text-[11px] font-bold tracking-[0.06em] text-faint uppercase">{label}</dt>
      <dd>{children}</dd>
    </div>
  );
}

function PatientCard({ row, now, onUnlink }: { row: PatientRow; now: Date; onUnlink: (patient: ClinicPatient) => void }) {
  return (
    <div className="p-4">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <PatientName row={row} size={40} />
        </div>
        <UnlinkButton row={row} onUnlink={onUnlink} />
      </div>
      {row.approved ? (
        <>
          <dl className="mt-3.5 grid grid-cols-2 gap-x-4 gap-y-3 rounded-xl border border-line bg-sheet p-3 @min-[620px]:grid-cols-4">
            <Stat label="Kepatuhan 7 hari">
              <AdherenceCell row={row} />
            </Stat>
            <Stat label="Terlewat hari ini">
              <MissedCell row={row} />
            </Stat>
            <Stat label="Tensi terakhir">
              <TensiCell row={row} now={now} />
            </Stat>
            <Stat label="Kontrol berikutnya">
              <VisitCell row={row} now={now} />
            </Stat>
          </dl>
          <div className="mt-3">
            <AlertPills alerts={row.alerts} max={4} />
          </div>
        </>
      ) : (
        <div className="mt-3 flex flex-wrap items-center gap-2">
          <Pill tone="warn" dot>
            Menunggu persetujuan
          </Pill>
          <span className="text-[12.5px] text-muted">{PENDING_NOTE}</span>
        </div>
      )}
    </div>
  );
}

function DirectorySkeleton() {
  return (
    <Card className="overflow-hidden" aria-busy aria-label="Memuat daftar pasien">
      <div className="flex flex-wrap gap-3 border-b border-line p-4">
        <Skeleton className="h-11 min-w-[220px] flex-1 rounded-xl" />
        <Skeleton className="h-9 w-80 max-w-full rounded-lg" />
      </div>
      <div className="divide-y divide-line">
        {Array.from({ length: 5 }, (_, i) => (
          <div key={i} className="flex items-center gap-4 px-5 py-4">
            <Skeleton className="size-9 rounded-full" />
            <div className="flex-1">
              <Skeleton className="h-3.5 w-44" />
              <Skeleton className="mt-2 h-3 w-56 max-w-full" />
            </div>
            <Skeleton className="hidden h-3.5 w-20 sm:block" />
            <Skeleton className="hidden h-5 w-28 rounded-full md:block" />
          </div>
        ))}
      </div>
    </Card>
  );
}
