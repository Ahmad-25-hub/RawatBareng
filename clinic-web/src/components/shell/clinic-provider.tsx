"use client";

import { useRouter } from "next/navigation";
import { createContext, use, useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import { summarize, type OverviewSummary } from "@/lib/clinic/overview";
import { OverviewStore, type OverviewState } from "@/lib/clinic/overview-store";
import { createOverviewRemote } from "@/lib/clinic/remote";
import type { AppUser, Clinic } from "@/lib/clinic/types";
import { getBrowserClient } from "@/lib/supabase/browser";
import { useNow } from "@/lib/use-now";

interface ClinicContextValue {
  user: AppUser;
  clinic: Clinic;
  overview: OverviewState;
  /** null selama jam belum diketahui (saat dirender di server). */
  summary: OverviewSummary | null;
  now: Date | null;
  refresh: () => void;
}

const ClinicContext = createContext<ClinicContextValue | null>(null);

/**
 * Akun, klinik, dan data beranda untuk semua halaman dashboard. Data dimuat
 * di browser dan diperbarui otomatis lewat Supabase Realtime.
 */
export function ClinicProvider({ user, clinic, children }: { user: AppUser; clinic: Clinic; children: ReactNode }) {
  const [store] = useState(() => new OverviewStore(clinic.id, createOverviewRemote(getBrowserClient)));
  const overview = useSyncExternalStore(store.subscribe, store.getSnapshot, store.getServerSnapshot);
  const now = useNow();
  const router = useRouter();

  useEffect(() => {
    void store.start();
    return () => store.stop();
  }, [store]);

  // Sesi berakhir di luar halaman ini, misalnya token tidak bisa diperbarui.
  useEffect(() => {
    const { data } = getBrowserClient().auth.onAuthStateChange((event) => {
      if (event === "SIGNED_OUT") router.replace("/masuk");
    });
    return () => data.subscription.unsubscribe();
  }, [router]);

  const summary = useMemo(() => (now ? summarize(overview.data, now) : null), [overview.data, now]);
  const refresh = useCallback(() => void store.refresh(), [store]);

  const value = useMemo(
    () => ({ user, clinic, overview, summary, now, refresh }),
    [user, clinic, overview, summary, now, refresh],
  );
  return <ClinicContext value={value}>{children}</ClinicContext>;
}

export function useClinic(): ClinicContextValue {
  const value = use(ClinicContext);
  if (!value) throw new Error("useClinic harus dipakai di dalam ClinicProvider");
  return value;
}

// ---------------------------------------------------------------------------
// Pesan singkat di bawah layar
// ---------------------------------------------------------------------------

const ToastContext = createContext<(message: string) => void>(() => {});

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toast, setToast] = useState<{ id: number; message: string } | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);

  const show = useCallback((message: string) => {
    clearTimeout(timer.current);
    setToast({ id: Date.now(), message });
    timer.current = setTimeout(() => setToast(null), 3500);
  }, []);

  return (
    <ToastContext value={show}>
      {children}
      <div aria-live="polite" className="pointer-events-none fixed inset-x-0 bottom-6 z-50 flex justify-center px-4">
        {toast && (
          <div
            key={toast.id}
            role="status"
            className="w-full max-w-[420px] animate-enter rounded-xl bg-ink px-4 py-3 text-sm font-semibold text-white shadow-float"
          >
            {toast.message}
          </div>
        )}
      </div>
    </ToastContext>
  );
}

export function useToast() {
  return use(ToastContext);
}
