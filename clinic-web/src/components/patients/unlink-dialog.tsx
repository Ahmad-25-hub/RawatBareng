"use client";

import { LoaderCircle, Unlink, UserX } from "lucide-react";
import { useState } from "react";
import { Dialog } from "@/components/dialog";
import { useClinic, useToast } from "@/components/shell/clinic-provider";
import { buttonClass, ErrorBanner } from "@/components/ui";
import { unlinkPatient } from "@/lib/clinic/patient-links";
import { createPatientLinkRemote } from "@/lib/clinic/remote";
import { isApproved, type ClinicPatient } from "@/lib/clinic/types";
import { formatShortDate, shortName } from "@/lib/format";
import { getBrowserClient } from "@/lib/supabase/browser";

/**
 * Konfirmasi lepas tautan pasien (fitur K6). Untuk pasien yang belum
 * menyetujui, artinya membatalkan permintaan.
 */
export function UnlinkDialog({ patient, onClose }: { patient: ClinicPatient | null; onClose: () => void }) {
  const [busy, setBusy] = useState(false);
  const approved = patient ? isApproved(patient) : false;
  const name = patient?.name ?? "";
  return (
    <Dialog
      open={patient !== null}
      onClose={onClose}
      busy={busy}
      icon={approved ? Unlink : UserX}
      tone="danger"
      title={approved ? `Lepas tautan dengan ${name}?` : `Batalkan permintaan ke ${name}?`}
      description={
        approved
          ? `Klinik tidak bisa lagi melihat obat, catatan kesehatan, dan jadwal kontrol ${shortName(name)}. Untuk menautkan lagi, perlu kode undangan baru dan persetujuan pasien.`
          : `Permintaan dikirim ${patient ? formatShortDate(patient.requestedAt) : ""} dan belum disetujui. Permintaan ini akan dihapus dari aplikasi pasien.`
      }
    >
      {patient && <UnlinkActions patient={patient} onDone={onClose} onBusyChange={setBusy} />}
    </Dialog>
  );
}

function UnlinkActions({
  patient,
  onDone,
  onBusyChange,
}: {
  patient: ClinicPatient;
  onDone: () => void;
  onBusyChange: (busy: boolean) => void;
}) {
  const { clinic, refresh } = useClinic();
  const toast = useToast();
  const [remote] = useState(() => createPatientLinkRemote(getBrowserClient));
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const approved = isApproved(patient);

  async function confirm() {
    setBusy(true);
    onBusyChange(true);
    setError(null);
    const result = await unlinkPatient(remote, clinic.id, patient.id);
    setBusy(false);
    onBusyChange(false);
    if (!result.ok) {
      setError(result.message);
      return;
    }
    refresh();
    toast(approved ? `Tautan dengan ${patient.name} dilepas.` : `Permintaan ke ${patient.name} dibatalkan.`);
    onDone();
  }

  return (
    <>
      <div aria-live="polite">
        {error && (
          <div className="mb-4 animate-enter">
            <ErrorBanner>{error}</ErrorBanner>
          </div>
        )}
      </div>
      <div className="flex flex-wrap justify-end gap-2.5">
        <button type="button" onClick={onDone} disabled={busy} className={buttonClass("outline")}>
          Batal
        </button>
        <button type="button" onClick={confirm} disabled={busy} className={buttonClass("danger")}>
          {busy && <LoaderCircle className="size-[18px] animate-spin" />}
          {approved ? "Lepas tautan" : "Batalkan permintaan"}
        </button>
      </div>
    </>
  );
}
