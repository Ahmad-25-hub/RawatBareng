"use client";

import Link from "next/link";
import { ChevronRight, CloudOff, Info, RotateCw, Search, UserPlus, Users } from "lucide-react";
import { useState } from "react";
import { useClinic } from "@/components/shell/clinic-provider";
import {
  Avatar,
  buttonClass,
  Card,
  cn,
  EmptyState,
  PageContainer,
  PageHeader,
  Pill,
  Skeleton,
} from "@/components/ui";
import { isApproved, type ClinicPatient } from "@/lib/clinic/types";
import { formatDayShort } from "@/lib/time";

/**
 * Daftar pasien klinik versi minimum: jalan masuk ke halaman detail (K4).
 * Tabel lengkap dengan filter, kolom kepatuhan, dan tambah/lepas pasien
 * dikerjakan pada K2/K6 dan akan menggantikan halaman ini.
 */
export function PatientList() {
  const { overview, refresh } = useClinic();
  const [query, setQuery] = useState("");

  const patients = overview.data.patients;
  const needle = query.trim().toLowerCase();
  const filtered = needle
    ? patients.filter(
        (patient) =>
          patient.name.toLowerCase().includes(needle) || patient.email.toLowerCase().includes(needle),
      )
    : patients;

  return (
    <PageContainer>
      <PageHeader
        title="Pasien"
        description="Pasien yang tertaut ke klinik Anda. Buka salah satu untuk melihat detail, obat, catatan, dan jadwal kontrol."
        actions={
          <button
            type="button"
            onClick={refresh}
            disabled={overview.loading}
            className={buttonClass("outline")}
          >
            <RotateCw className={cn("size-[18px]", overview.loading && "animate-spin")} />
            Muat ulang
          </button>
        }
      />

      <div className="mt-6">
        {!overview.updatedAt ? (
          overview.error ? (
            <Card className="p-8">
              <EmptyState
                icon={CloudOff}
                title="Data belum bisa dimuat"
                message={overview.error}
                action={
                  <button type="button" onClick={refresh} className={buttonClass("primary")}>
                    Coba lagi
                  </button>
                }
              />
            </Card>
          ) : (
            <Card className="p-4" aria-busy aria-label="Memuat pasien">
              <Skeleton className="h-10 w-full rounded-xl" />
              <div className="mt-4 space-y-3">
                {[0, 1, 2, 3].map((i) => (
                  <div key={i} className="flex items-center gap-3">
                    <Skeleton className="size-9 rounded-full" />
                    <Skeleton className="h-3 flex-1" />
                    <Skeleton className="h-3 w-20" />
                  </div>
                ))}
              </div>
            </Card>
          )
        ) : patients.length === 0 ? (
          <Card className="p-8">
            <EmptyState
              icon={UserPlus}
              title="Belum ada pasien yang menyetujui tautan"
              message="Pasien muncul di sini setelah petugas memasukkan kode undangannya dan pasien menyetujui dari aplikasi HP."
            />
          </Card>
        ) : (
          <Card className="overflow-hidden">
            <div className="flex flex-wrap items-center gap-3 border-b border-line p-3">
              <label className="relative flex h-10 min-w-[220px] flex-1 items-center">
                <Search className="pointer-events-none absolute left-3 size-[18px] text-muted" />
                <span className="sr-only">Cari pasien</span>
                <input
                  type="search"
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  placeholder="Cari nama atau email pasien"
                  className="h-10 w-full rounded-xl border border-line-strong bg-white pr-3 pl-10 text-[13.5px] font-semibold shadow-card transition-[border-color] placeholder:font-medium placeholder:text-faint hover:border-faint focus:border-primary focus-visible:outline-none"
                />
              </label>
              <p className="text-[12.5px] text-muted">
                {filtered.length} dari {patients.length} pasien
              </p>
            </div>

            {filtered.length === 0 ? (
              <div className="p-6">
                <EmptyState
                  icon={Users}
                  title="Pasien tidak ditemukan"
                  message={`Tidak ada pasien yang cocok dengan “${query}”.`}
                />
              </div>
            ) : (
              <div>
                <div className="mx-1 mt-1.5 mb-1 hidden gap-x-3 rounded-[10px] bg-sheet px-3.5 py-[9px] text-[11px] font-bold tracking-[0.07em] text-faint @min-[640px]:grid grid-cols-[4fr_2fr_2.4fr_auto]">
                  <span>PASIEN</span>
                  <span>STATUS</span>
                  <span>TAUTAN</span>
                  <span className="sr-only">Buka</span>
                </div>
                <ul className="divide-y divide-line/70">
                  {filtered.map((patient) => (
                    <li key={patient.id}>
                      <PatientRow patient={patient} />
                    </li>
                  ))}
                </ul>
              </div>
            )}
          </Card>
        )}
      </div>

      <p className="mt-4 flex items-start gap-2 text-[12.5px] leading-snug text-muted">
        <Info className="mt-px size-4 shrink-0" />
        <span>
          Ini versi minimum daftar pasien, cukup untuk membuka detail pasien. Tabel lengkap dengan kolom kepatuhan,
          filter, serta tambah dan lepas pasien (K2/K6) menyusul.
        </span>
      </p>
    </PageContainer>
  );
}

function PatientRow({ patient }: { patient: ClinicPatient }) {
  const approved = isApproved(patient);
  const content = (
    <>
      <span className="flex min-w-0 items-center gap-3">
        <Avatar name={patient.name} size={34} />
        <span className="min-w-0">
          <span className="block truncate text-[13.5px] font-bold">{patient.name}</span>
          <span className="block truncate text-[12px] text-muted">{patient.email || "Tanpa email"}</span>
        </span>
      </span>
      <span className="hidden @min-[640px]:flex">
        {approved ? (
          <Pill tone="ok" dot>
            Disetujui
          </Pill>
        ) : (
          <Pill tone="warn" dot>
            Menunggu
          </Pill>
        )}
      </span>
      <span className="hidden truncate text-[12.5px] text-muted @min-[640px]:block">
        {approved && patient.approvedAt
          ? `Sejak ${formatDayShort(patient.approvedAt)}`
          : `Diminta ${formatDayShort(patient.requestedAt)}`}
      </span>
      <span className="flex items-center justify-end gap-2">
        <span className="@min-[640px]:hidden">
          {approved ? <Pill tone="ok">Disetujui</Pill> : <Pill tone="warn">Menunggu</Pill>}
        </span>
        {approved ? <ChevronRight className="size-5 shrink-0 text-faint" /> : null}
      </span>
    </>
  );

  const className = cn(
    "grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-3 px-3.5 py-3 @min-[640px]:grid-cols-[4fr_2fr_2.4fr_auto]",
    approved ? "transition-colors hover:bg-ink/[0.035]" : "opacity-70",
  );

  if (!approved) {
    return (
      <div className={className} title="Menunggu persetujuan pasien dari aplikasi HP">
        {content}
      </div>
    );
  }

  return (
    <Link href={`/pasien/${encodeURIComponent(patient.id)}`} className={className}>
      {content}
    </Link>
  );
}
