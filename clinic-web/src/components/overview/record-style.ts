import type { LucideIcon } from "lucide-react";
import { Droplet, HeartPulse, MessageCircle } from "lucide-react";
import type { Tone } from "@/components/ui";
import { recordLevel, type HealthRecord, type RecordType } from "@/lib/clinic/types";

/** Label, ikon, dan warna untuk jenis catatan. */
export function recordTypeStyle(type: RecordType): { label: string; icon: LucideIcon; tone: Tone } {
  switch (type) {
    case "tensi":
      return { label: "Tensi", icon: HeartPulse, tone: "primary" };
    case "gulaDarah":
      return { label: "Gula darah", icon: Droplet, tone: "magenta" };
    case "keluhan":
      return { label: "Keluhan", icon: MessageCircle, tone: "info" };
  }
}

/** Penilaian catatan memakai batas yang sama dengan aplikasi HP. */
export function recordLevelStyle(record: HealthRecord): { label: string; tone: Tone } {
  if (record.type === "keluhan") return { label: "Keluhan", tone: "info" };
  switch (recordLevel(record)) {
    case "tinggi":
      return { label: "Tinggi", tone: "danger" };
    case "rendah":
      return { label: "Rendah", tone: "warn" };
    default:
      return { label: "Normal", tone: "ok" };
  }
}
