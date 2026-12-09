import type { Metadata } from "next";
import { CalendarCheck, ChartLine, HeartPulse, Shield } from "lucide-react";
import { Brand } from "@/components/ui";
import { hasSupabaseConfig } from "@/lib/config";
import { LoginForm } from "./login-form";

export const metadata: Metadata = { title: "Masuk" };

/**
 * Layar masuk petugas klinik (fitur K1). Layar lebar: panel perkenalan di
 * kiri, formulir di kanan. Layar sempit hanya menampilkan formulir.
 */
export default function LoginPage() {
  return (
    <div className="grid min-h-dvh grid-cols-1 bg-white lg:grid-cols-[minmax(0,11fr)_minmax(0,10fr)]">
      <div className="hidden p-3 lg:block">
        <Showcase />
      </div>
      <main className="flex items-center justify-center px-6 py-10 sm:px-8">
        <div className="w-full max-w-[400px]">
          <div className="mb-12 lg:hidden">
            <Brand />
          </div>
          <LoginForm configMissing={!hasSupabaseConfig} />
        </div>
      </main>
    </div>
  );
}

const FEATURES = [
  {
    icon: ChartLine,
    title: "Kepatuhan minum obat",
    text: "Riwayat minum 7 dan 30 hari untuk setiap pasien.",
  },
  {
    icon: HeartPulse,
    title: "Peringatan tensi & gula darah",
    text: "Pasien dengan angka di luar batas tampil paling atas.",
  },
  {
    icon: CalendarCheck,
    title: "Jadwal kontrol",
    text: "Dibuat dari klinik, langsung muncul di HP pasien dan keluarga.",
  },
];

/** Panel perkenalan di sisi kiri layar masuk. */
function Showcase() {
  return (
    <aside className="sticky top-3 isolate flex h-[calc(100dvh-24px)] flex-col overflow-hidden rounded-3xl bg-[linear-gradient(135deg,#15102f_0%,#251a66_55%,#4630c4_100%)] text-white">
      <div
        aria-hidden
        className="absolute inset-0 -z-10 bg-[radial-gradient(rgb(255_255_255/0.08)_1px,transparent_1.3px)] bg-size-[24px_24px]"
      />
      <div
        aria-hidden
        className="absolute -top-36 -right-24 -z-10 size-[460px] rounded-full bg-[radial-gradient(closest-side,rgb(139_108_255/0.5),transparent)]"
      />
      <div
        aria-hidden
        className="absolute -bottom-44 -left-36 -z-10 size-[520px] rounded-full bg-[radial-gradient(closest-side,rgb(59_111_245/0.5),transparent)]"
      />

      <div className="flex min-h-full flex-col justify-between gap-12 overflow-y-auto px-12 pt-10 pb-9">
        <Brand onDark />

        <div>
          <p className="text-xs font-bold tracking-[0.15em] text-white/50">DASHBOARD KLINIK</p>
          <h1 className="mt-4 max-w-[520px] text-[42px] leading-[1.1] font-extrabold tracking-[-0.02em] text-balance">
            Pantau pasien kronis dari satu layar.
          </h1>
          <p className="mt-[18px] max-w-[470px] text-base leading-relaxed text-white/70">
            Kepatuhan minum obat, tensi, gula darah, dan keluhan yang dicatat pasien di HP langsung tersaji untuk
            tim klinik.
          </p>

          <ul className="mt-9 max-w-[470px] divide-y divide-white/8 rounded-[20px] border border-white/12 bg-white/[0.06] backdrop-blur-sm">
            {FEATURES.map(({ icon: Icon, title, text }) => (
              <li key={title} className="flex gap-3.5 p-4">
                <span className="inline-flex size-[38px] shrink-0 items-center justify-center rounded-[11px] bg-white/10">
                  <Icon className="size-[19px]" />
                </span>
                <span>
                  <span className="block text-[14.5px] font-bold">{title}</span>
                  <span className="mt-0.5 block text-[13px] leading-snug text-white/60">{text}</span>
                </span>
              </li>
            ))}
          </ul>
        </div>

        <p className="flex items-center gap-2.5 text-[13px] text-white/55">
          <Shield className="size-[18px] shrink-0" />
          Data pasien hanya tampil setelah pasien memberi izin dari aplikasinya.
        </p>
      </div>
    </aside>
  );
}
