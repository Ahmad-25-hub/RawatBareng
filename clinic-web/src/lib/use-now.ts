import { useSyncExternalStore } from "react";

// Jam bersama untuk semua komponen. Di server nilainya null: halaman dirender
// tanpa jam dulu, lalu browser mengisinya dengan waktu dan zona waktu
// perangkat (misalnya WIB). Dengan begitu "Hari ini" dan sapaan selalu benar.

let current: Date | null = null;
const listeners = new Set<() => void>();
let timer: ReturnType<typeof setInterval> | undefined;

function tick() {
  current = new Date();
  for (const listener of listeners) listener();
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  timer ??= setInterval(tick, 60_000);
  return () => {
    listeners.delete(listener);
    if (listeners.size === 0) {
      clearInterval(timer);
      timer = undefined;
    }
  };
}

const getSnapshot = () => (current ??= new Date());
const getServerSnapshot = () => null;

/** Waktu sekarang, diperbarui setiap menit. null selama dirender di server. */
export function useNow(): Date | null {
  return useSyncExternalStore(subscribe, getSnapshot, getServerSnapshot);
}
