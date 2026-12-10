import { VISIT_FIELD_LIMITS, VISIT_PAST_TOLERANCE_DAYS, VISIT_UNCONFIRMED_DAYS } from "../constants";
import {
  addDay,
  dayFromKey,
  dayKey,
  daysBetweenDays,
  jakartaDay,
  jakartaInstant,
  jakartaParts,
  monthName,
  shortMonthName,
  shortWeekdayName,
  startOfWeek,
  weekdayName,
} from "../time";
import type { ControlVisit } from "./types";

// Agenda dan formulir jadwal kontrol (K5).

export type VisitStatus = "akan-datang" | "hari-ini" | "terlewat" | "selesai";

export const VISIT_STATUS_LABEL: Record<VisitStatus, string> = {
  "akan-datang": "Akan datang",
  "hari-ini": "Hari ini",
  terlewat: "Terlewat",
  selesai: "Selesai",
};

/** Status satu jadwal pada waktu [now]. */
export function visitStatus(visit: ControlVisit, now: Date): VisitStatus {
  if (visit.done) return "selesai";
  const days = daysBetweenDays(jakartaDay(now), jakartaDay(visit.date));
  if (days === 0) return "hari-ini";
  if (days < 0) return "terlewat";
  return "akan-datang";
}

// Dipakai bersama detail pasien (K4), daftar pasien (K2), dan "Perlu
// ditindaklanjuti" (K3), supaya ketiganya menilai jadwal dengan cara yang sama:
// per hari kalender WIB, bukan per jam. Jadwal dari HP hanya berisi tanggal
// (jam 00.00), jadi pada hari kontrol itu sendiri jadwalnya belum "lewat".

/** Jadwal yang tanggalnya sudah lewat dan belum ditandai selesai (sampai 30 hari), terbaru dulu. */
export function unconfirmedVisits(visits: ControlVisit[], now: Date): ControlVisit[] {
  const today = jakartaDay(now);
  return visits
    .filter(
      (visit) =>
        visitStatus(visit, now) === "terlewat" &&
        daysBetweenDays(jakartaDay(visit.date), today) <= VISIT_UNCONFIRMED_DAYS,
    )
    .sort((a, b) => b.date.getTime() - a.date.getTime());
}

/** Jadwal terdekat yang belum selesai, mulai hari ini. */
export function nextVisitOf(visits: ControlVisit[], now: Date): ControlVisit | null {
  return (
    visits
      .filter((visit) => {
        const status = visitStatus(visit, now);
        return status === "hari-ini" || status === "akan-datang";
      })
      .sort((a, b) => a.date.getTime() - b.date.getTime())[0] ?? null
  );
}

export interface AgendaDay {
  day: Date;
  /** "Senin" */
  weekday: string;
  /** "Sen" */
  shortWeekday: string;
  isToday: boolean;
  visits: ControlVisit[];
}

/** Tujuh hari Senin–Minggu, masing-masing dengan jadwalnya. */
export function agendaWeek(visits: ControlVisit[], weekStart: Date, now: Date): AgendaDay[] {
  const todayKey = dayKey(jakartaDay(now));
  const byDay = new Map<string, ControlVisit[]>();
  for (const visit of visits) {
    const key = dayKey(jakartaDay(visit.date));
    const list = byDay.get(key);
    if (list) list.push(visit);
    else byDay.set(key, [visit]);
  }

  return Array.from({ length: 7 }, (_, index) => {
    const day = addDay(weekStart, index);
    const key = dayKey(day);
    return {
      day,
      weekday: weekdayName(day),
      shortWeekday: shortWeekdayName(day),
      isToday: key === todayKey,
      visits: (byDay.get(key) ?? []).sort((a, b) => a.date.getTime() - b.date.getTime()),
    };
  });
}

/** "7 – 13 Desember 2026", atau "28 Des – 3 Januari 2027" lintas bulan. */
export function weekLabel(weekStart: Date): string {
  const weekEnd = addDay(weekStart, 6);
  const tail = `${monthName(weekEnd)} ${weekEnd.getUTCFullYear()}`;
  if (weekStart.getUTCMonth() === weekEnd.getUTCMonth()) {
    return `${weekStart.getUTCDate()} – ${weekEnd.getUTCDate()} ${tail}`;
  }
  return `${weekStart.getUTCDate()} ${shortMonthName(weekStart)} – ${weekEnd.getUTCDate()} ${tail}`;
}

/** Batas instant untuk query satu pekan (Senin 00.00 sampai Senin berikutnya). */
export function weekRange(weekStart: Date): { from: Date; to: Date } {
  return { from: jakartaInstant(weekStart, 0, 0), to: jakartaInstant(addDay(weekStart, 7), 0, 0) };
}

/** Pekan yang memuat satu hari. */
export function weekOf(day: Date): Date {
  return startOfWeek(day);
}

export interface VisitFormInput {
  patientId: string;
  /** "YYYY-MM-DD" */
  date: string;
  /** "HH:mm" */
  time: string;
  place: string;
  doctor: string;
  note: string;
  done: boolean;
}

export type VisitFormErrors = Partial<Record<keyof VisitFormInput, string>>;

export interface VisitFormContext {
  /** Pasien klinik dengan tautan disetujui. */
  approvedPatientIds: Set<string>;
  now: Date;
  /** Saat mengubah jadwal lama, tanggal di masa lalu tetap boleh disimpan. */
  editing: boolean;
}

export const EMPTY_VISIT_FORM: VisitFormInput = {
  patientId: "",
  date: "",
  time: "",
  place: "",
  doctor: "",
  note: "",
  done: false,
};

/** Memeriksa isian formulir; objek kosong berarti sudah benar. */
export function validateVisitForm(input: VisitFormInput, context: VisitFormContext): VisitFormErrors {
  const errors: VisitFormErrors = {};

  if (!input.patientId) errors.patientId = "Pilih pasien terlebih dulu.";
  else if (!context.approvedPatientIds.has(input.patientId)) {
    errors.patientId = "Pasien ini belum menyetujui tautan klinik.";
  }

  if (!input.date) errors.date = "Tanggal kontrol wajib diisi.";
  else if (!/^\d{4}-\d{2}-\d{2}$/.test(input.date)) errors.date = "Format tanggal belum benar.";
  else if (!context.editing) {
    const days = daysBetweenDays(jakartaDay(context.now), dayFromKey(input.date));
    if (days < -VISIT_PAST_TOLERANCE_DAYS) errors.date = "Tanggal kontrol tidak boleh di masa lalu.";
  }

  if (!input.time) errors.time = "Jam kontrol wajib diisi.";
  else if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(input.time)) errors.time = "Format jam belum benar (contoh 09.30).";

  if (!input.place.trim()) errors.place = "Tempat kontrol wajib diisi.";
  else if (input.place.trim().length > VISIT_FIELD_LIMITS.place) {
    errors.place = `Tempat maksimal ${VISIT_FIELD_LIMITS.place} karakter.`;
  }

  if (input.doctor.trim().length > VISIT_FIELD_LIMITS.doctor) {
    errors.doctor = `Dokter maksimal ${VISIT_FIELD_LIMITS.doctor} karakter.`;
  }
  if (input.note.trim().length > VISIT_FIELD_LIMITS.note) {
    errors.note = `Catatan maksimal ${VISIT_FIELD_LIMITS.note} karakter.`;
  }

  return errors;
}

export function hasErrors(errors: VisitFormErrors): boolean {
  return Object.keys(errors).length > 0;
}

/** Tanggal dan jam isian menjadi satu saat (WIB). */
export function visitInstantOf(input: Pick<VisitFormInput, "date" | "time">): Date | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(input.date) || !/^\d{2}:\d{2}$/.test(input.time)) return null;
  const [hour, minute] = input.time.split(":").map((part) => Number.parseInt(part, 10));
  return jakartaInstant(dayFromKey(input.date), hour, minute);
}

/** Nilai awal formulir dari jadwal yang sedang diubah. */
export function formFromVisit(visit: ControlVisit): VisitFormInput {
  const parts = jakartaParts(visit.date);
  return {
    patientId: visit.patientId,
    date: dayKey(jakartaDay(visit.date)),
    time: `${String(parts.hour).padStart(2, "0")}:${String(parts.minute).padStart(2, "0")}`,
    place: visit.place,
    doctor: visit.doctor,
    note: visit.note,
    done: visit.done,
  };
}
