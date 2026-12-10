"use client";

import { LoaderCircle, Send, UserPlus } from "lucide-react";
import { useState, type FormEvent } from "react";
import { Dialog } from "@/components/dialog";
import { useClinic, useToast } from "@/components/shell/clinic-provider";
import { buttonClass, ErrorBanner } from "@/components/ui";
import { INVITE_CODE_LENGTH, normalizeInviteCode, requestPatientLink } from "@/lib/clinic/patient-links";
import { createPatientLinkRemote } from "@/lib/clinic/remote";
import { getBrowserClient } from "@/lib/supabase/browser";

const STEPS = [
  "Pasien membuka aplikasi RawatBareng, tab Keluarga, lalu menyebutkan kode undangannya.",
  "Petugas memasukkan kode di sini. Statusnya menunggu persetujuan.",
  "Pasien menyetujui klinik dari menu Klinik saya. Datanya langsung tampil di dashboard.",
];

/** Tambah pasien dengan kode undangan 6 huruf (fitur K6). */
export function AddPatientDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [busy, setBusy] = useState(false);
  return (
    <Dialog
      open={open}
      onClose={onClose}
      busy={busy}
      icon={UserPlus}
      title="Tambah pasien"
      description="Klinik baru bisa melihat data pasien setelah pasien menyetujuinya dari aplikasi."
    >
      <AddPatientForm onDone={onClose} onBusyChange={setBusy} />
    </Dialog>
  );
}

function AddPatientForm({ onDone, onBusyChange }: { onDone: () => void; onBusyChange: (busy: boolean) => void }) {
  const { clinic, refresh } = useClinic();
  const toast = useToast();
  const [remote] = useState(() => createPatientLinkRemote(getBrowserClient));
  const [code, setCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    onBusyChange(true);
    setError(null);
    const result = await requestPatientLink(remote, clinic.id, code);
    setBusy(false);
    onBusyChange(false);
    if (!result.ok) {
      setError(result.message);
      return;
    }
    refresh();
    toast(`Permintaan terkirim ke pemilik kode ${normalizeInviteCode(code)}. Menunggu persetujuan pasien.`);
    onDone();
  }

  return (
    <form onSubmit={submit} noValidate>
      <ol className="space-y-2.5 rounded-xl border border-line bg-sheet p-3.5">
        {STEPS.map((step, i) => (
          <li key={step} className="flex gap-2.5 text-[13px] leading-snug text-ink-soft">
            <span className="inline-flex size-5 shrink-0 items-center justify-center rounded-full bg-primary/10 text-[11px] font-extrabold text-primary tabular">
              {i + 1}
            </span>
            {step}
          </li>
        ))}
      </ol>

      <label className="mt-5 block">
        <span className="mb-2 block text-[13.5px] font-bold text-ink-soft">Kode undangan pasien</span>
        <input
          name="kode"
          value={code}
          onChange={(event) => {
            setCode(event.target.value.toUpperCase());
            setError(null);
          }}
          readOnly={busy}
          autoFocus
          autoComplete="off"
          autoCapitalize="characters"
          spellCheck={false}
          maxLength={INVITE_CODE_LENGTH + 2}
          placeholder="Contoh: SITI24"
          aria-invalid={error ? true : undefined}
          className="h-14 w-full rounded-xl border border-line-strong bg-white px-4 text-center text-[22px] font-extrabold tracking-[0.35em] text-ink uppercase shadow-card transition-[border-color,box-shadow] placeholder:text-[15px] placeholder:font-semibold placeholder:tracking-normal placeholder:text-faint placeholder:normal-case hover:border-faint focus:border-primary focus:shadow-[0_0_0_4px_rgb(124_92_252/0.12)] focus-visible:outline-none read-only:bg-sheet aria-invalid:border-danger"
        />
      </label>

      <div aria-live="polite">
        {error && (
          <div className="animate-enter pt-3.5">
            <ErrorBanner>{error}</ErrorBanner>
          </div>
        )}
      </div>

      <div className="mt-6 flex flex-wrap justify-end gap-2.5">
        <button type="button" onClick={onDone} disabled={busy} className={buttonClass("outline")}>
          Batal
        </button>
        <button type="submit" disabled={busy} className={buttonClass("primary")}>
          {busy ? <LoaderCircle className="size-[18px] animate-spin" /> : <Send className="size-[18px]" />}
          {busy ? "Mengirim…" : "Kirim permintaan"}
        </button>
      </div>
    </form>
  );
}
