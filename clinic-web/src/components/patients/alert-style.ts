import type { LucideIcon } from "lucide-react";
import { AlarmClockOff, CalendarX, Droplet, HeartPulse, MessageCircle, TrendingDown } from "lucide-react";
import type { Tone } from "@/components/ui";
import type { AlertKind } from "@/lib/clinic/alerts";
import {
  ADHERENCE_TARGET_PERCENT,
  COMPLAINT_RECENT_DAYS,
  MISSED_DOSE_STREAK,
  VISIT_UNCONFIRMED_DAYS,
} from "@/lib/constants";

/** Ikon dan warna setiap jenis peringatan K3. */
export const ALERT_STYLE: Record<AlertKind, { icon: LucideIcon; tone: Tone }> = {
  tensi: { icon: HeartPulse, tone: "danger" },
  gulaDarah: { icon: Droplet, tone: "magenta" },
  dosisTerlewat: { icon: AlarmClockOff, tone: "danger" },
  keluhanBaru: { icon: MessageCircle, tone: "info" },
  kepatuhanRendah: { icon: TrendingDown, tone: "warn" },
  kontrolBelumSelesai: { icon: CalendarX, tone: "primary" },
};

/** Penjelasan aturan untuk petugas, urut dari yang paling mendesak. */
export const ALERT_RULES: { kind: AlertKind; title: string; text: string }[] = [
  { kind: "tensi", title: "Tensi di luar batas", text: "Tensi terakhir tinggi mulai 140/90, atau rendah di bawah 90/60" },
  { kind: "gulaDarah", title: "Gula darah", text: "Gula darah terakhir tinggi mulai 200, atau rendah di bawah 70 mg/dL" },
  {
    kind: "dosisTerlewat",
    title: "Dosis terlewat",
    text: `Dosis hari ini tidak dijawab sampai 1 jam, atau ${MISSED_DOSE_STREAK} kali berturut-turut`,
  },
  {
    kind: "keluhanBaru",
    title: "Keluhan baru",
    text: `Ada keluhan yang dicatat dalam ${COMPLAINT_RECENT_DAYS} hari terakhir`,
  },
  {
    kind: "kepatuhanRendah",
    title: "Kepatuhan rendah",
    text: `Kepatuhan minum obat 7 hari di bawah ${ADHERENCE_TARGET_PERCENT}%`,
  },
  {
    kind: "kontrolBelumSelesai",
    title: "Kontrol belum dikonfirmasi",
    text: `Tanggal kontrol sudah lewat (sampai ${VISIT_UNCONFIRMED_DAYS} hari), tetapi belum ditandai selesai`,
  },
];
