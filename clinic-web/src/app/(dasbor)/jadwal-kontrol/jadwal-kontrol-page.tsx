"use client";

import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
  CalendarDays,
  CalendarPlus,
  ChevronLeft,
  ChevronRight,
  CloudOff,
  Hospital,
  Pencil,
  Plus,
  RotateCw,
  Trash2,
} from "lucide-react";
import { useEffect, useMemo, useState, useSyncExternalStore, useTransition } from "react";
import { VISIT_STATUS_STYLE } from "@/components/pasien/parts";
import { VisitForm, visitSummaryLabel } from "@/components/jadwal/visit-form";
import { useClinic, useToast } from "@/components/shell/clinic-provider";
import {
  buttonClass,
  Card,
  cn,
  EmptyState,
  iconButtonClass,
  PageContainer,
  PageHeader,
  Pill,
  Skeleton,
} from "@/components/ui";
import {
  agendaWeek,
  EMPTY_VISIT_FORM,
  formFromVisit,
  hasErrors,
  validateVisitForm,
  visitStatus,
  weekLabel,
  weekOf,
  type VisitFormErrors,
  type VisitFormInput,
} from "@/lib/clinic/agenda";
import { isApproved, type ControlVisit } from "@/lib/clinic/types";
import { AgendaStore } from "@/lib/clinic/visits-store";
import { createVisitsRemote } from "@/lib/clinic/visits-remote";
import { getBrowserClient } from "@/lib/supabase/browser";
import { addDay, dayKey, formatInstantTime, jakartaDay, shortMonthName } from "@/lib/time";
import { createControlVisit, deleteControlVisitAction, updateControlVisitAction } from "./actions";

/**
 * Halaman jadwal kontrol (K5): agenda mingguan semua pasien klinik dan
 * formulir buat/ubah/hapus jadwal milik klinik sendiri.
 */
export function JadwalKontrolPage() {
  const { clinic, overview, now, refresh } = useClinic();
  const toast = useToast();
  const params = useSearchParams();
  const presetPatient = params.get("pasien") ?? "";

  const [store] = useState(() => new AgendaStore(clinic.id, createVisitsRemote(getBrowserClient)));
  const agenda = useSyncExternalStore(store.subscribe, store.getSnapshot, store.getServerSnapshot);

  useAgendaStore(store);

  const patients = overview.data.patients.filter(isApproved);
  const patientsById = new Map(overview.data.patients.map((patient) => [patient.id, patient]));
  const todayKey = now ? dayKey(jakartaDay(now)) : "";

  const [form, setForm] = useState<VisitFormInput>(() => ({ ...EMPTY_VISIT_FORM, patientId: presetPatient }));
  const [editing, setEditing] = useState<ControlVisit | null>(null);
  const [errors, setErrors] = useState<VisitFormErrors>({});
  const [message, setMessage] = useState<string | null>(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [pending, startTransition] = useTransition();

  // Tanggal dan jam kosong memakai nilai bawaan (hari ini, 09.00) tanpa
  // menulis state di dalam effect.
  const shownForm = useMemo(
    () => ({ ...form, date: form.date || todayKey, time: form.time || "09:00" }),
    [form, todayKey],
  );

  function setField(patch: Partial<VisitFormInput>) {
    setForm((current) => ({ ...current, ...patch }));
  }

  function resetForm(keepPatient = true) {
    setEditing(null);
    setErrors({});
    setMessage(null);
    setConfirmDelete(false);
    setForm((current) => ({
      ...EMPTY_VISIT_FORM,
      date: todayKey,
      time: "09:00",
      patientId: keepPatient ? current.patientId : "",
    }));
  }

  function startCreate(day?: Date) {
    setEditing(null);
    setErrors({});
    setMessage(null);
    setConfirmDelete(false);
    setForm((current) => ({
      ...EMPTY_VISIT_FORM,
      date: day ? dayKey(day) : todayKey,
      time: "09:00",
      patientId: current.patientId,
    }));
  }

  function startEdit(visit: ControlVisit) {
    setEditing(visit);
    setForm(formFromVisit(visit));
    setErrors({});
    setMessage(null);
    setConfirmDelete(false);
    document.getElementById("form-jadwal")?.scrollIntoView({ behavior: "smooth", block: "start" });
  }

  function submit() {
    if (!now) return;
    const localErrors = validateVisitForm(shownForm, {
      approvedPatientIds: new Set(patients.map((patient) => patient.id)),
      now,
      editing: editing !== null,
    });
    setErrors(localErrors);
    if (hasErrors(localErrors)) {
      setMessage("Periksa kembali isian jadwal.");
      return;
    }

    startTransition(async () => {
      const result = editing
        ? await updateControlVisitAction(editing.id, shownForm)
        : await createControlVisit(shownForm);
      if (!result.ok) {
        setErrors(result.errors ?? {});
        setMessage(result.message);
        return;
      }
      toast(result.message);
      resetForm();
      await store.refresh();
      refresh();
    });
  }

  function remove() {
    if (!editing) return;
    startTransition(async () => {
      const result = await deleteControlVisitAction(editing.id);
      if (!result.ok) {
        setMessage(result.message);
        return;
      }
      toast(result.message);
      resetForm();
      await store.refresh();
      refresh();
    });
  }

  const days = now ? agendaWeek(agenda.visits, agenda.weekStart, now) : [];
  const hasVisits = agenda.visits.length > 0;

  return (
    <PageContainer>
      <PageHeader
        title="Jadwal kontrol"
        description="Agenda semua pasien klinik per pekan, dan jadwal yang dibuat dari dashboard ini."
        actions={
          <>
            <button
              type="button"
              onClick={() => void store.refresh()}
              disabled={agenda.loading}
              className={buttonClass("outline")}
            >
              <RotateCw className={cn("size-[18px]", agenda.loading && "animate-spin")} />
              Muat ulang
            </button>
            <button
              type="button"
              onClick={() => {
                startCreate();
                document.getElementById("form-jadwal")?.scrollIntoView({ behavior: "smooth", block: "start" });
              }}
              className={buttonClass("primary")}
            >
              <CalendarPlus className="size-[18px]" />
              Buat jadwal
            </button>
          </>
        }
      />

      <div className="mt-6 grid gap-5 @min-[1100px]:grid-cols-[minmax(0,1fr)_390px]">
        <div className="min-w-0 space-y-4">
          <Card className="flex flex-wrap items-center justify-between gap-3 p-3">
            <div className="flex items-center gap-1.5">
              <button
                type="button"
                onClick={() => void store.goToWeek(addDay(agenda.weekStart, -7))}
                disabled={agenda.loading}
                aria-label="Pekan sebelumnya"
                className={iconButtonClass("border border-line bg-white")}
              >
                <ChevronLeft className="size-5" />
              </button>
              <button
                type="button"
                onClick={() => void store.goToWeek(weekOf(jakartaDay(now ?? new Date())))}
                disabled={agenda.loading}
                className={buttonClass("outline", "sm")}
              >
                Minggu ini
              </button>
              <button
                type="button"
                onClick={() => void store.goToWeek(addDay(agenda.weekStart, 7))}
                disabled={agenda.loading}
                aria-label="Pekan berikutnya"
                className={iconButtonClass("border border-line bg-white")}
              >
                <ChevronRight className="size-5" />
              </button>
            </div>
            <div className="text-right">
              <p className="text-[14px] font-extrabold">{weekLabel(agenda.weekStart)}</p>
              <p className="text-[12px] text-muted">
                {agenda.loading && !agenda.updatedAt ? "Memuat…" : `${agenda.visits.length} jadwal`}
              </p>
            </div>
          </Card>

          {agenda.error ? (
            <Card className="p-8">
              <EmptyState
                icon={CloudOff}
                title="Agenda belum bisa dimuat"
                message={agenda.error}
                action={
                  <button type="button" onClick={() => void store.refresh()} className={buttonClass("primary")}>
                    Coba lagi
                  </button>
                }
              />
            </Card>
          ) : !agenda.updatedAt ? (
            <AgendaSkeleton />
          ) : null}

          {agenda.updatedAt && !hasVisits && (
            <Card className="flex items-start gap-2.5 bg-sheet px-4 py-3">
              <CalendarDays className="mt-px size-[18px] shrink-0 text-muted" />
              <p className="text-[12.5px] leading-relaxed text-muted">
                Belum ada jadwal pekan ini. Klik tombol tambah pada hari yang diinginkan, atau isi formulir di samping.
              </p>
            </Card>
          )}

          {days.map((day) => (
            <section
              key={day.day.toISOString()}
              aria-label={`${day.weekday}, ${day.day.getUTCDate()} ${shortMonthName(day.day)}`}
              className={cn(
                "overflow-hidden rounded-2xl border bg-white shadow-card",
                day.isToday ? "border-primary/30" : "border-line",
              )}
            >
              <header className="flex items-center justify-between gap-2 border-b border-line px-4 py-2.5">
                <div className="flex min-w-0 items-center gap-2">
                  <p className={cn("truncate text-[13.5px] font-extrabold", day.isToday && "text-primary")}>
                    {day.weekday}, {day.day.getUTCDate()} {shortMonthName(day.day)}
                  </p>
                  {day.isToday && <Pill tone="primary">Hari ini</Pill>}
                </div>
                <div className="flex shrink-0 items-center gap-1.5">
                  <span className="text-[12px] text-muted">
                    {day.visits.length === 0 ? "Tidak ada jadwal" : `${day.visits.length} jadwal`}
                  </span>
                  <button
                    type="button"
                    onClick={() => startCreate(day.day)}
                    aria-label={`Tambah jadwal pada ${day.weekday}, ${day.day.getUTCDate()} ${shortMonthName(day.day)}`}
                    className={iconButtonClass("size-8")}
                  >
                    <Plus className="size-[18px]" />
                  </button>
                </div>
              </header>

              {day.visits.length > 0 && (
                <ul className="divide-y divide-line/70">
                  {day.visits.map((visit) => {
                    const status = VISIT_STATUS_STYLE[visitStatus(visit, now ?? new Date())];
                    const own = visit.clinicId === clinic.id;
                    const patient = patientsById.get(visit.patientId);
                    return (
                      <li key={visit.id} className="px-3.5 py-3">
                        <div className="flex items-start gap-3">
                          <span className="w-11 shrink-0 pt-0.5 text-[13px] font-extrabold tabular">
                            {formatInstantTime(visit.date)}
                          </span>
                          <div className="min-w-0 flex-1">
                            <div className="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1">
                              {patient && isApproved(patient) ? (
                                <Link
                                  href={`/pasien/${encodeURIComponent(visit.patientId)}`}
                                  className="truncate text-[13.5px] font-bold hover:text-primary hover:underline"
                                >
                                  {patient.name}
                                </Link>
                              ) : (
                                <span className="truncate text-[13.5px] font-bold">Pasien</span>
                              )}
                              <Pill tone={status.tone}>{status.label}</Pill>
                            </div>
                            <p className="mt-0.5 truncate text-[12.5px] text-ink-soft">
                              {visit.place}
                              {visit.doctor ? ` · ${visit.doctor}` : ""}
                            </p>
                            {visit.note && <p className="mt-0.5 truncate text-[12px] text-muted">“{visit.note}”</p>}
                            <p className="mt-1 flex items-center gap-1 text-[11.5px] font-bold text-primary">
                              <Hospital className="size-3 shrink-0" />
                              <span className="truncate">
                                {own
                                  ? "Dijadwalkan klinik ini"
                                  : visit.clinicName
                                    ? `Dijadwalkan oleh ${visit.clinicName}`
                                    : "Dibuat pasien dari aplikasi HP"}
                              </span>
                            </p>
                          </div>
                          {own && (
                            <div className="flex shrink-0 items-center gap-0.5">
                              <button
                                type="button"
                                onClick={() => startEdit(visit)}
                                aria-label={`Ubah jadwal ${patient?.name ?? "pasien"}`}
                                title="Ubah jadwal"
                                className={iconButtonClass("size-8")}
                              >
                                <Pencil className="size-[16px]" />
                              </button>
                              <button
                                type="button"
                                onClick={() => {
                                  startEdit(visit);
                                  setConfirmDelete(true);
                                }}
                                aria-label={`Hapus jadwal ${patient?.name ?? "pasien"}`}
                                title="Hapus jadwal"
                                className={iconButtonClass("size-8 hover:bg-danger/[0.08] hover:text-danger")}
                              >
                                <Trash2 className="size-[16px]" />
                              </button>
                            </div>
                          )}
                        </div>
                      </li>
                    );
                  })}
                </ul>
              )}
            </section>
          ))}
        </div>

        <aside id="form-jadwal" className="min-w-0 scroll-mt-4 self-start @min-[1100px]:sticky @min-[1100px]:top-4">
          <VisitForm
            mode={editing ? "edit" : "create"}
            form={shownForm}
            errors={errors}
            message={message}
            pending={pending}
            patients={patients}
            patientsLoading={!overview.updatedAt}
            editingLabel={
              editing
                ? visitSummaryLabel(patientsById.get(editing.patientId)?.name, shownForm.date, shownForm.time)
                : null
            }
            confirmDelete={confirmDelete}
            onChange={setField}
            onSubmit={submit}
            onCancel={() => resetForm()}
            onRequestDelete={() => setConfirmDelete(true)}
            onConfirmDelete={remove}
            onCancelDelete={() => setConfirmDelete(false)}
          />
        </aside>
      </div>
    </PageContainer>
  );
}

/** Menyalakan agenda saat halaman tampil dan menghentikannya saat ditutup. */
function useAgendaStore(store: AgendaStore) {
  useEffect(() => {
    void store.start();
    return () => store.stop();
  }, [store]);
}

function AgendaSkeleton() {  return (
    <div className="space-y-4" aria-busy aria-label="Memuat agenda">
      {[0, 1, 2].map((i) => (
        <Card key={i} className="p-4">
          <Skeleton className="h-3.5 w-40" />
          <div className="mt-4 space-y-3">
            <Skeleton className="h-10 w-full rounded-xl" />
            <Skeleton className="h-10 w-2/3 rounded-xl" />
          </div>
        </Card>
      ))}
    </div>
  );
}
