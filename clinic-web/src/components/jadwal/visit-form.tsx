"use client";

import { CalendarPlus, Check, LoaderCircle, Trash2, TriangleExclamationPoint, X } from "lucide-react";
import type { ReactNode } from "react";
import { buttonClass, Card, cn, ErrorBanner, Pill } from "@/components/ui";
import { hasErrors, type VisitFormErrors, type VisitFormInput } from "@/lib/clinic/agenda";
import type { ClinicPatient } from "@/lib/clinic/types";
import { formatDay, dayFromKey } from "@/lib/time";

const INPUT =
  "h-11 w-full rounded-xl border border-line-strong bg-white px-3.5 text-[14px] font-semibold text-ink shadow-card transition-[border-color,box-shadow] placeholder:font-medium placeholder:text-faint hover:border-faint focus:border-primary focus:shadow-[0_0_0_4px_rgb(124_92_252/0.12)] focus-visible:outline-none disabled:bg-sheet";

const LABEL = "mb-1.5 block text-[13px] font-bold text-ink-soft";

function FieldError({ children }: { children?: string }) {
  if (!children) return null;
  return (
    <p className="mt-1.5 flex items-start gap-1.5 text-[12px] font-semibold text-danger">
      <TriangleExclamationPoint className="mt-px size-3.5 shrink-0" />
      {children}
    </p>
  );
}

function Field({
  label,
  htmlFor,
  error,
  hint,
  children,
}: {
  label: string;
  htmlFor: string;
  error?: string;
  hint?: string;
  children: ReactNode;
}) {
  return (
    <div>
      <label htmlFor={htmlFor} className={LABEL}>
        {label}
      </label>
      {children}
      {hint && !error && <p className="mt-1.5 text-[11.5px] leading-snug text-muted">{hint}</p>}
      <FieldError>{error}</FieldError>
    </div>
  );
}

export interface VisitFormProps {
  mode: "create" | "edit";
  form: VisitFormInput;
  errors: VisitFormErrors;
  message: string | null;
  pending: boolean;
  patients: ClinicPatient[];
  patientsLoading: boolean;
  /** Ringkasan jadwal yang sedang diubah, misalnya "Ibu Siti · 12 Des 2026". */
  editingLabel: string | null;
  confirmDelete: boolean;
  onChange: (patch: Partial<VisitFormInput>) => void;
  onSubmit: () => void;
  onCancel: () => void;
  onRequestDelete: () => void;
  onConfirmDelete: () => void;
  onCancelDelete: () => void;
}

/** Formulir buat/ubah jadwal kontrol. Isi formulir dipegang halaman induk. */
export function VisitForm({
  mode,
  form,
  errors,
  message,
  pending,
  patients,
  patientsLoading,
  editingLabel,
  confirmDelete,
  onChange,
  onSubmit,
  onCancel,
  onRequestDelete,
  onConfirmDelete,
  onCancelDelete,
}: VisitFormProps) {
  const editing = mode === "edit";

  return (
    <Card className="flex flex-col p-4">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <h2 className="text-[15.5px] font-extrabold tracking-[-0.01em]">
            {editing ? "Ubah jadwal kontrol" : "Buat jadwal kontrol"}
          </h2>
          <p className="mt-1 text-[12.5px] leading-snug text-muted">
            {editing
              ? editingLabel ?? "Perubahan langsung terlihat di HP pasien."
              : "Jadwal langsung muncul di HP pasien dan keluarga dengan nama klinik Anda."}
          </p>
        </div>
        <Pill tone="primary">{editing ? "Ubah" : "Baru"}</Pill>
      </div>

      <form
        className="mt-4 space-y-3.5"
        onSubmit={(event) => {
          event.preventDefault();
          onSubmit();
        }}
        noValidate
      >
        <Field label="Pasien" htmlFor="jadwal-pasien" error={errors.patientId}>
          <select
            id="jadwal-pasien"
            value={form.patientId}
            onChange={(event) => onChange({ patientId: event.target.value })}
            disabled={pending || patientsLoading}
            className={cn(INPUT, "pr-8")}
          >
            <option value="">{patientsLoading ? "Memuat pasien…" : "Pilih pasien"}</option>
            {patients.map((patient) => (
              <option key={patient.id} value={patient.id}>
                {patient.name}
              </option>
            ))}
          </select>
          {patients.length === 0 && !patientsLoading && (
            <p className="mt-1.5 text-[11.5px] leading-snug text-muted">
              Belum ada pasien yang menyetujui tautan klinik.
            </p>
          )}
        </Field>

        <div className="grid grid-cols-2 gap-3">
          <Field label="Tanggal" htmlFor="jadwal-tanggal" error={errors.date}>
            <input
              id="jadwal-tanggal"
              type="date"
              value={form.date}
              onChange={(event) => onChange({ date: event.target.value })}
              disabled={pending}
              className={cn(INPUT, "tabular")}
            />
          </Field>
          <Field label="Jam (WIB)" htmlFor="jadwal-jam" error={errors.time}>
            <input
              id="jadwal-jam"
              type="time"
              value={form.time}
              onChange={(event) => onChange({ time: event.target.value })}
              disabled={pending}
              className={cn(INPUT, "tabular")}
            />
          </Field>
        </div>

        <Field label="Tempat" htmlFor="jadwal-tempat" error={errors.place}>
          <input
            id="jadwal-tempat"
            type="text"
            value={form.place}
            placeholder="Contoh: RSUD Kota, Poli Penyakit Dalam"
            onChange={(event) => onChange({ place: event.target.value })}
            disabled={pending}
            className={INPUT}
          />
        </Field>

        <Field label="Dokter" htmlFor="jadwal-dokter" error={errors.doctor} hint="Boleh dikosongkan.">
          <input
            id="jadwal-dokter"
            type="text"
            value={form.doctor}
            placeholder="Contoh: Poli Penyakit Dalam · dr. Hendra"
            onChange={(event) => onChange({ doctor: event.target.value })}
            disabled={pending}
            className={INPUT}
          />
        </Field>

        <Field label="Catatan" htmlFor="jadwal-catatan" error={errors.note} hint="Contoh: bawa buku kontrol dan hasil lab.">
          <textarea
            id="jadwal-catatan"
            value={form.note}
            rows={3}
            onChange={(event) => onChange({ note: event.target.value })}
            disabled={pending}
            className={cn(INPUT, "h-auto resize-y py-2.5 leading-relaxed")}
          />
        </Field>

        <label className="flex cursor-pointer items-start gap-2.5 rounded-xl border border-line bg-sheet px-3.5 py-3">
          <input
            type="checkbox"
            checked={form.done}
            onChange={(event) => onChange({ done: event.target.checked })}
            disabled={pending}
            className="mt-0.5 size-4 shrink-0 accent-[var(--color-primary)]"
          />
          <span>
            <span className="block text-[13.5px] font-bold">Tandai selesai</span>
            <span className="block text-[12px] leading-snug text-muted">
              Aktifkan jika pasien sudah datang kontrol. Jadwal selesai tidak dihitung sebagai terlewat.
            </span>
          </span>
        </label>

        {message && (
          <div aria-live="polite">
            <ErrorBanner>{message}</ErrorBanner>
          </div>
        )}

        <div className="flex flex-wrap items-center gap-2 pt-1">
          <button type="submit" disabled={pending} className={buttonClass("primary", "md", "flex-1")}>
            {pending ? (
              <>
                <LoaderCircle className="size-4 animate-spin" />
                Menyimpan…
              </>
            ) : (
              <>
                {editing ? <Check className="size-[18px]" /> : <CalendarPlus className="size-[18px]" />}
                {editing ? "Simpan perubahan" : "Simpan jadwal"}
              </>
            )}
          </button>
          {editing && (
            <button type="button" onClick={onCancel} disabled={pending} className={buttonClass("outline", "md")}>
              <X className="size-[18px]" />
              Batal
            </button>
          )}
        </div>
      </form>

      {editing && (
        <div className="mt-3 border-t border-line pt-3">
          {confirmDelete ? (
            <div className="rounded-xl border border-danger/25 bg-danger/[0.06] p-3">
              <p className="text-[13px] font-bold text-danger-ink">Hapus jadwal ini?</p>
              <p className="mt-0.5 text-[12px] leading-snug text-danger-ink/80">
                Jadwal akan hilang dari HP pasien juga. Tindakan ini tidak bisa dibatalkan.
              </p>
              <div className="mt-2.5 flex gap-2">
                <button
                  type="button"
                  onClick={onConfirmDelete}
                  disabled={pending}
                  className={buttonClass("primary", "sm", "bg-danger hover:bg-danger-ink")}
                >
                  <Trash2 className="size-4" />
                  Ya, hapus
                </button>
                <button type="button" onClick={onCancelDelete} disabled={pending} className={buttonClass("ghost", "sm")}>
                  Batal
                </button>
              </div>
            </div>
          ) : (
            <button
              type="button"
              onClick={onRequestDelete}
              disabled={pending}
              className={buttonClass("ghost", "sm", "text-danger hover:bg-danger/[0.07] hover:text-danger-ink")}
            >
              <Trash2 className="size-4" />
              Hapus jadwal
            </button>
          )}
        </div>
      )}

      {!editing && hasErrors(errors) && (
        <p className="mt-3 text-[11.5px] leading-snug text-muted">
          Periksa kembali isian yang bertanda merah sebelum menyimpan.
        </p>
      )}
    </Card>
  );
}

/** Tanggal panjang untuk ringkasan suntingan. */
export function visitSummaryLabel(patientName: string | undefined, date: string, time: string): string {
  if (!date) return patientName ?? "Jadwal kontrol";
  const day = formatDay(dayFromKey(date));
  return [patientName, `${day} · ${time.replace(":", ".")} WIB`].filter(Boolean).join(" · ");
}
