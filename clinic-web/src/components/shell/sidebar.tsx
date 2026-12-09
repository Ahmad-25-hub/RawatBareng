"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { ChevronsUpDown, LogOut, ShieldCheck } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Avatar, Brand, cn } from "@/components/ui";
import { isApproved, type Clinic } from "@/lib/clinic/types";
import { useClinic } from "./clinic-provider";
import { isActive, NAV_PAGES, type NavPage } from "./nav";

// Menu samping. Satu komponen untuk tiga ukuran layar:
// - ≥ 1200 px (`wide:`): menu lengkap.
// - 760–1200 px: menu ikon dengan keterangan saat disorot.
// - Di dalam laci layar HP (`drawer:`): menu lengkap.
// Kelas dasarnya untuk menu ikon; `wide:` dan `drawer:` membuatnya lengkap.

const FULL_ONLY = "hidden wide:flex drawer:flex";
const ICON_ONLY = "wide:hidden drawer:hidden";

export function Sidebar({ onNavigate }: { onNavigate?: () => void }) {
  const { user, clinic, overview } = useClinic();
  const pathname = usePathname();
  const pending = overview.data.patients.filter((p) => !isApproved(p)).length;

  return (
    <div className="flex h-full w-full flex-col px-3.5 pt-[18px] pb-3 wide:pr-3 drawer:pr-3">
      <div className="flex justify-center wide:justify-start wide:px-1.5 drawer:justify-start drawer:px-1.5">
        <span className={ICON_ONLY}>
          <Brand compact />
        </span>
        <span className={FULL_ONLY}>
          <Brand />
        </span>
      </div>

      <div className="mt-6">
        <div className={cn("group relative flex justify-center", ICON_ONLY)}>
          <ClinicMonogram clinic={clinic} size={40} />
          <Tooltip>{clinic.name}</Tooltip>
        </div>
        <ClinicCard clinic={clinic} className={FULL_ONLY} />
      </div>

      <nav aria-label="Menu utama" className="mt-[22px]">
        {(["Menu", "Lainnya"] as const).map((section, i) => (
          <div key={section} className={cn(i > 0 && "mt-3.5")}>
            <p className="hidden px-3 pb-2 text-[11px] font-bold tracking-[0.1em] text-faint uppercase wide:block drawer:block">
              {section}
            </p>
            {i > 0 && <hr className={cn("mx-3 mb-2.5 border-line", ICON_ONLY)} />}
            <ul className="space-y-1">
              {NAV_PAGES.filter((page) => page.section === section).map((page) => (
                <li key={page.href}>
                  <NavItem
                    page={page}
                    active={isActive(page, pathname)}
                    count={page.href === "/pasien" ? pending : 0}
                    onNavigate={onNavigate}
                  />
                </li>
              ))}
            </ul>
          </div>
        ))}
      </nav>

      <div className="flex-1" />

      <div
        className={cn(
          "mb-3 hidden rounded-[14px] border border-primary/12 bg-primary-soft/70 p-3.5",
          "wide:tall:block drawer:tall:block",
        )}
      >
        <p className="flex items-center gap-2 text-[13px] font-bold">
          <ShieldCheck className="size-4 shrink-0 text-primary" />
          Data terlindungi
        </p>
        <p className="mt-1.5 text-xs leading-normal text-ink-soft">
          Klinik hanya melihat pasien yang sudah memberi izin dari aplikasinya.
        </p>
      </div>

      <UserMenu name={user.name} email={user.email} />
    </div>
  );
}

function NavItem({
  page,
  active,
  count,
  onNavigate,
}: {
  page: NavPage;
  active: boolean;
  count: number;
  onNavigate?: () => void;
}) {
  const Icon = page.icon;
  return (
    <Link
      href={page.href}
      onClick={onNavigate}
      aria-current={active ? "page" : undefined}
      aria-label={page.label}
      className={cn(
        "group relative flex h-10 items-center justify-center gap-3 rounded-[10px] border text-sm transition-[background-color,border-color,box-shadow] duration-150",
        "wide:justify-start wide:px-3 drawer:justify-start drawer:px-3",
        active
          ? "border-line bg-white font-bold text-ink shadow-card"
          : "border-transparent font-semibold text-ink-soft hover:bg-ink/[0.04]",
      )}
    >
      <span className="relative">
        <Icon className={cn("size-5", active ? "text-primary" : "text-muted")} strokeWidth={active ? 2.3 : 2} />
        {count > 0 && (
          <span
            className={cn(
              "absolute -top-1.5 -right-2.5 min-w-[18px] rounded-full border-2 border-canvas bg-primary px-1 text-center text-[10px] leading-[14px] font-extrabold text-white tabular",
              ICON_ONLY,
            )}
          >
            {count}
          </span>
        )}
      </span>
      <span className="hidden flex-1 truncate wide:block drawer:block">{page.label}</span>
      {count > 0 && (
        <span
          title={`${count} menunggu persetujuan pasien`}
          className="hidden min-w-[22px] justify-center rounded-full bg-primary px-[7px] py-0.5 text-[11.5px] font-extrabold text-white tabular wide:inline-flex drawer:inline-flex"
        >
          {count}
        </span>
      )}
      {page.soon && (
        <span className="hidden rounded-md bg-ghost px-[7px] py-0.5 text-[10.5px] font-bold text-muted wide:inline-flex drawer:inline-flex">
          Segera
        </span>
      )}
      <Tooltip>{page.label}</Tooltip>
    </Link>
  );
}

/** Keterangan di samping menu ikon saat disorot. */
function Tooltip({ children }: { children: string }) {
  return (
    <span
      role="tooltip"
      className={cn(
        "pointer-events-none absolute top-1/2 left-full z-50 ml-3 -translate-y-1/2 rounded-lg bg-ink px-2.5 py-1.5 text-xs font-semibold whitespace-nowrap text-white opacity-0 shadow-float transition-opacity duration-150 group-hover:opacity-100 group-focus-visible:opacity-100",
        ICON_ONLY,
      )}
    >
      {children}
    </span>
  );
}

/** Kotak inisial klinik, contoh "KS" untuk Klinik Sehat Bersama. */
function ClinicMonogram({ clinic, size = 36 }: { clinic: Clinic; size?: number }) {
  const initials = clinic.name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((word) => word[0].toUpperCase())
    .join("");
  return (
    <span
      className="inline-flex shrink-0 items-center justify-center bg-[linear-gradient(135deg,#2b1f6e,#4b36c9)] font-extrabold tracking-[0.03em] text-white"
      style={{ width: size, height: size, borderRadius: size * 0.3, fontSize: size * 0.36 }}
    >
      {initials}
    </span>
  );
}

function ClinicCard({ clinic, className }: { clinic: Clinic; className?: string }) {
  return (
    <div className={cn("items-center gap-[11px] rounded-[14px] border border-line bg-white p-2.5 shadow-card", className)}>
      <ClinicMonogram clinic={clinic} />
      <div className="min-w-0 flex-1">
        <p className="truncate text-[13.5px] font-bold">{clinic.name}</p>
        <p className="truncate text-xs text-muted">{clinic.address || "Klinik terdaftar"}</p>
      </div>
    </div>
  );
}

/** Tombol akun di bawah menu, berisi pilihan keluar. */
function UserMenu({ name, email }: { name: string; email: string }) {
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const close = (event: MouseEvent | KeyboardEvent) => {
      if (event instanceof KeyboardEvent ? event.key === "Escape" : !root.current?.contains(event.target as Node)) {
        setOpen(false);
      }
    };
    document.addEventListener("mousedown", close);
    document.addEventListener("keydown", close);
    return () => {
      document.removeEventListener("mousedown", close);
      document.removeEventListener("keydown", close);
    };
  }, [open]);

  return (
    <div ref={root} className="relative">
      <button
        type="button"
        onClick={() => setOpen((value) => !value)}
        aria-expanded={open}
        aria-haspopup="menu"
        aria-label="Akun"
        className="flex w-full items-center justify-center gap-2.5 rounded-xl p-1.5 text-left transition-colors hover:bg-ink/[0.04] wide:justify-start wide:p-2 drawer:justify-start drawer:p-2"
      >
        <Avatar name={name} size={34} />
        <span className="hidden min-w-0 flex-1 flex-col wide:flex drawer:flex">
          <span className="truncate text-[13.5px] font-bold">{name}</span>
          <span className="truncate text-xs text-muted">{email}</span>
        </span>
        <ChevronsUpDown className="hidden size-[18px] shrink-0 text-muted wide:block drawer:block" />
      </button>

      {open && (
        <div
          role="menu"
          className={cn(
            "absolute bottom-0 left-full z-50 ml-2 w-60 animate-enter rounded-xl border border-line bg-white p-1.5 shadow-float",
            "wide:bottom-full wide:left-0 wide:mb-2 wide:ml-0 wide:w-full drawer:bottom-full drawer:left-0 drawer:mb-2 drawer:ml-0 drawer:w-full",
          )}
        >
          <div className="px-3 pt-2 pb-2.5">
            <p className="truncate text-[13.5px] font-bold">{name}</p>
            <p className="truncate text-[12.5px] text-muted">{email}</p>
          </div>
          <hr className="border-line" />
          <form action="/keluar" method="post" className="pt-1.5">
            <button
              type="submit"
              role="menuitem"
              className="flex h-10 w-full items-center gap-2.5 rounded-lg px-3 text-[13.5px] font-bold text-danger transition-colors hover:bg-danger/[0.07]"
            >
              <LogOut className="size-[18px]" />
              Keluar
            </button>
          </form>
        </div>
      )}
    </div>
  );
}
