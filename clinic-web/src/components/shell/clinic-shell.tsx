"use client";

import { usePathname } from "next/navigation";
import { useEffect, useRef, type ReactNode } from "react";
import type { AppUser, Clinic } from "@/lib/clinic/types";
import { ClinicProvider, ToastProvider } from "./clinic-provider";
import { Sidebar } from "./sidebar";
import { TopBar } from "./top-bar";

/**
 * Kerangka dashboard: menu samping, baris atas, dan isi halaman.
 *
 * Lebar ≥ 1200 px: menu lengkap. 760–1200 px: menu ikon. Lebih sempit: menu
 * dibuka dari tombol di kiri atas, sebagai laci.
 */
export function ClinicShell({ user, clinic, children }: { user: AppUser; clinic: Clinic; children: ReactNode }) {
  return (
    <ClinicProvider user={user} clinic={clinic}>
      <ToastProvider>
        <Frame>{children}</Frame>
      </ToastProvider>
    </ClinicProvider>
  );
}

function Frame({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const drawer = useRef<HTMLDialogElement>(null);
  const closeDrawer = () => drawer.current?.close();

  // Laci ditutup jika layar dilebarkan sampai menu samping tampil.
  useEffect(() => {
    const wide = window.matchMedia("(min-width: 47.5rem)");
    const onChange = () => {
      if (wide.matches) drawer.current?.close();
    };
    wide.addEventListener("change", onChange);
    return () => wide.removeEventListener("change", onChange);
  }, []);

  return (
    <div className="flex h-dvh overflow-hidden bg-canvas">
      <aside className="hidden w-[76px] shrink-0 rail:flex wide:w-64">
        <Sidebar />
      </aside>

      <dialog
        ref={drawer}
        data-drawer
        aria-label="Menu"
        onClick={(event) => {
          if (event.target === event.currentTarget) closeDrawer();
        }}
        className="m-0 h-dvh max-h-none w-[272px] max-w-[85vw] bg-canvas p-0 shadow-float backdrop:bg-ink/35 backdrop:backdrop-blur-[2px] open:animate-drawer-in backdrop:open:animate-fade-in"
      >
        <Sidebar onNavigate={closeDrawer} />
      </dialog>

      <div className="flex min-w-0 flex-1 flex-col rail:py-2.5 rail:pr-2.5">
        <div className="flex min-h-0 flex-1 flex-col overflow-hidden bg-sheet rail:rounded-2xl rail:border rail:border-line rail:shadow-card">
          <TopBar onMenu={() => drawer.current?.showModal()} />
          <main key={pathname} className="@container min-h-0 flex-1 animate-enter overflow-y-auto">
            {children}
          </main>
        </div>
      </div>
    </div>
  );
}
