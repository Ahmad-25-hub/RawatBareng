// Format tanggal, jam, dan nama dalam bahasa Indonesia. Sama dengan
// lib/utils.dart di aplikasi HP. Semua waktu memakai zona waktu perangkat.

const DAYS = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];
const SHORT_DAYS = ["Min", "Sen", "Sel", "Rab", "Kam", "Jum", "Sab"];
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

const DAY_MS = 24 * 60 * 60 * 1000;

/** Tanggal tanpa jam (pukul 00.00 waktu setempat). */
export function dateOnly(date: Date): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate());
}

/** Tanggal [days] hari setelah [date], pukul 00.00. Negatif untuk mundur. */
export function addDays(date: Date, days: number): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
}

/** Selisih hari kalender dari [from] ke [to]. Positif jika [to] lebih akhir. */
export function daysBetween(from: Date, to: Date): number {
  const a = Date.UTC(from.getFullYear(), from.getMonth(), from.getDate());
  const b = Date.UTC(to.getFullYear(), to.getMonth(), to.getDate());
  return Math.round((b - a) / DAY_MS);
}

export function isSameDay(a: Date, b: Date): boolean {
  return daysBetween(a, b) === 0;
}

/** Senin pada pekan [day]. */
export function weekStartOf(day: Date): Date {
  return addDays(day, -((day.getDay() + 6) % 7));
}

/** Contoh: "Senin, 5 Desember 2026" */
export function formatDate(date: Date): string {
  return `${DAYS[date.getDay()]}, ${date.getDate()} ${MONTHS[date.getMonth()]} ${date.getFullYear()}`;
}

/** Contoh: "5 Des 2026" */
export function formatShortDate(date: Date): string {
  return `${date.getDate()} ${shortMonth(date)} ${date.getFullYear()}`;
}

/** Contoh: "Sen" */
export function shortDay(date: Date): string {
  return SHORT_DAYS[date.getDay()];
}

/** Contoh: "Des" */
export function shortMonth(date: Date): string {
  return MONTHS[date.getMonth()].slice(0, 3);
}

/** Contoh: "07.05" */
export function formatTime(date: Date): string {
  const hh = String(date.getHours()).padStart(2, "0");
  const mm = String(date.getMinutes()).padStart(2, "0");
  return `${hh}.${mm}`;
}

/** "Hari ini, 07.12", "Kemarin, 19.30", atau "Sen, 7 Des · 08.00". */
export function whenLabel(time: Date, now: Date): string {
  const days = daysBetween(time, now);
  if (days === 0) return `Hari ini, ${formatTime(time)}`;
  if (days === 1) return `Kemarin, ${formatTime(time)}`;
  return `${shortDay(time)}, ${time.getDate()} ${shortMonth(time)} · ${formatTime(time)}`;
}

/** "Hari ini", "Besok", atau "5 hari lagi". */
export function daysUntilLabel(days: number): string {
  if (days === 0) return "Hari ini";
  if (days === 1) return "Besok";
  return `${days} hari lagi`;
}

export function greeting(now: Date): string {
  const hour = now.getHours();
  if (hour < 11) return "Selamat pagi";
  if (hour < 15) return "Selamat siang";
  if (hour < 18) return "Selamat sore";
  return "Selamat malam";
}

const TITLES = ["ibu", "bu", "bapak", "pak"];

/** Nama panggilan: "Ibu Siti Aminah" → "Ibu Siti", "Rina Wulandari" → "Rina". */
export function shortName(name: string): string {
  const words = name.trim().split(/\s+/);
  if (words.length > 1 && TITLES.includes(words[0].toLowerCase())) {
    return `${words[0]} ${words[1]}`;
  }
  return words[0] ?? "";
}

/** "Ibu Siti Aminah" → "SA" */
export function initialsOf(name: string): string {
  const initials = name
    .split(/\s+/)
    .filter((word) => word && !TITLES.includes(word.toLowerCase()))
    .slice(0, 2)
    .map((word) => word[0])
    .join("")
    .toUpperCase();
  return initials || "?";
}
