import { CLINIC_TIME_ZONE } from "./constants";

// Kalender dan jam Asia/Jakarta.
//
// Dashboard klinik selalu memakai WIB, bukan zona waktu perangkat: petugas
// bisa membuka dashboard dari laptop dengan zona lain, sedangkan jam minum obat
// pasien tercatat dalam WIB (lihat supabase/seed_demo.sql). Karena itu tanggal
// "hari" di sini disimpan sebagai penanda UTC tengah malam, bukan Date lokal.
//
// Dua jenis nilai:
// - "Hari" (day): Date pada UTC 00.00, hanya tanggalnya yang berarti.
// - "Saat" (instant): Date biasa dari database, ditampilkan dalam WIB.

interface Parts {
  year: number;
  month: number; // 1-12
  day: number; // 1-31
  hour: number;
  minute: number;
}

const formatter = new Intl.DateTimeFormat("en-GB", {
  timeZone: CLINIC_TIME_ZONE,
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
});

/** Bagian tanggal dan jam sebuah saat, menurut WIB. */
export function jakartaParts(instant: Date): Parts {
  const parts = formatter.formatToParts(instant);
  const pick = (type: Intl.DateTimeFormatPartTypes) => {
    const value = parts.find((part) => part.type === type)?.value ?? "0";
    return Number.parseInt(value, 10);
  };
  return { year: pick("year"), month: pick("month"), day: pick("day"), hour: pick("hour"), minute: pick("minute") };
}

/** Selisih WIB terhadap UTC dalam milidetik pada saat tertentu. */
function offsetMs(instant: Date): number {
  const p = jakartaParts(instant);
  const wall = Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute);
  return wall - Math.floor(instant.getTime() / 60_000) * 60_000;
}

/** Hari (UTC 00.00) dari sebuah saat menurut WIB. */
export function jakartaDay(instant: Date): Date {
  const p = jakartaParts(instant);
  return new Date(Date.UTC(p.year, p.month - 1, p.day));
}

/** Saat (instant) untuk jam dinding WIB pada hari dan jam tertentu. */
export function jakartaInstant(day: Date, hour: number, minute: number): Date {
  const { year, month, day: date } = dayParts(day);
  const wall = Date.UTC(year, month - 1, date, hour, minute);
  // Dua putaran supaya tetap benar bila zona setempat berubah offset.
  const first = new Date(wall - offsetMs(new Date(wall)));
  return new Date(wall - offsetMs(first));
}

/** Hari dari kunci "YYYY-MM-DD". */
export function dayFromKey(key: string): Date {
  const [year, month, day] = key.split("-").map((part) => Number.parseInt(part, 10));
  return new Date(Date.UTC(year, month - 1, day));
}

/** Kunci "YYYY-MM-DD" sebuah hari. */
export function dayKey(day: Date): string {
  const { year, month, day: date } = dayParts(day);
  return `${pad(year, 4)}-${pad(month, 2)}-${pad(date, 2)}`;
}

export function dayParts(day: Date) {
  return { year: day.getUTCFullYear(), month: day.getUTCMonth() + 1, day: day.getUTCDate() };
}

export function addDay(day: Date, amount: number): Date {
  return new Date(Date.UTC(day.getUTCFullYear(), day.getUTCMonth(), day.getUTCDate() + amount));
}

/** Senin pada pekan hari tersebut. */
export function startOfWeek(day: Date): Date {
  return addDay(day, -((day.getUTCDay() + 6) % 7));
}

/** Selisih hari kalender [from] ke [to]. */
export function daysBetweenDays(from: Date, to: Date): number {
  return Math.round((startOfDay(to).getTime() - startOfDay(from).getTime()) / 86_400_000);
}

function startOfDay(day: Date): Date {
  return new Date(Date.UTC(day.getUTCFullYear(), day.getUTCMonth(), day.getUTCDate()));
}

const WEEKDAYS = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];
const SHORT_WEEKDAYS = ["Min", "Sen", "Sel", "Rab", "Kam", "Jum", "Sab"];
const MONTHS = [
  "Januari",
  "Februari",
  "Maret",
  "April",
  "Mei",
  "Juni",
  "Juli",
  "Agustus",
  "September",
  "Oktober",
  "November",
  "Desember",
];

/** "Senin" */
export function weekdayName(day: Date): string {
  return WEEKDAYS[day.getUTCDay()];
}

/** "Sen" */
export function shortWeekdayName(day: Date): string {
  return SHORT_WEEKDAYS[day.getUTCDay()];
}

/** "Desember" */
export function monthName(day: Date): string {
  return MONTHS[day.getUTCMonth()];
}

/** "Des" */
export function shortMonthName(day: Date): string {
  return MONTHS[day.getUTCMonth()].slice(0, 3);
}

/** "Senin, 7 Desember 2026" */
export function formatDay(day: Date): string {
  return `${weekdayName(day)}, ${day.getUTCDate()} ${monthName(day)} ${day.getUTCFullYear()}`;
}

/** "7 Des 2026" */
export function formatDayShort(day: Date): string {
  return `${day.getUTCDate()} ${shortMonthName(day)} ${day.getUTCFullYear()}`;
}

/** "07.05" dari sebuah saat, menurut WIB. */
export function formatInstantTime(instant: Date): string {
  const p = jakartaParts(instant);
  return `${pad(p.hour, 2)}.${pad(p.minute, 2)}`;
}

/** "Senin, 7 Desember 2026" dari sebuah saat, menurut WIB. */
export function formatInstantDate(instant: Date): string {
  return formatDay(jakartaDay(instant));
}

/** "Senin, 7 Desember 2026 · 07.05" dari sebuah saat, menurut WIB. */
export function formatInstantDateTime(instant: Date): string {
  return `${formatInstantDate(instant)} · ${formatInstantTime(instant)}`;
}

/** "Hari ini, 07.12", "Kemarin, 19.30", atau "Sen, 7 Des · 08.00". */
export function instantWhenLabel(instant: Date, now: Date): string {
  const days = daysBetweenDays(jakartaDay(instant), jakartaDay(now));
  if (days === 0) return `Hari ini, ${formatInstantTime(instant)}`;
  if (days === 1) return `Kemarin, ${formatInstantTime(instant)}`;
  if (days === -1) return `Besok, ${formatInstantTime(instant)}`;
  const day = jakartaDay(instant);
  return `${shortWeekdayName(day)}, ${day.getUTCDate()} ${shortMonthName(day)} · ${formatInstantTime(instant)}`;
}

/** "Hari ini", "Besok", "Kemarin", atau "5 hari lagi". */
export function relativeDayLabel(days: number): string {
  if (days === 0) return "Hari ini";
  if (days === 1) return "Besok";
  if (days === -1) return "Kemarin";
  return days > 1 ? `${days} hari lagi` : `${Math.abs(days)} hari lalu`;
}

function pad(value: number, size: number): string {
  return String(value).padStart(size, "0");
}
