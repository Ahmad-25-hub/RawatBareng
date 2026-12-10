import type { LucideIcon } from "lucide-react";
import { CalendarDays, ChartColumn, LayoutDashboard, Users } from "lucide-react";

export interface NavPage {
  href: string;
  label: string;
  icon: LucideIcon;
  section: "Menu" | "Lainnya";
  /** Belum dikerjakan sama sekali, diberi tanda "Segera". */
  soon?: boolean;
}

export const NAV_PAGES: NavPage[] = [
  { href: "/", label: "Beranda", icon: LayoutDashboard, section: "Menu" },
  { href: "/pasien", label: "Pasien", icon: Users, section: "Menu" },
  { href: "/jadwal-kontrol", label: "Jadwal kontrol", icon: CalendarDays, section: "Menu" },
  { href: "/laporan", label: "Laporan", icon: ChartColumn, section: "Lainnya", soon: true },
];

export function isActive(page: NavPage, pathname: string): boolean {
  if (page.href === "/") return pathname === "/";
  return pathname === page.href || pathname.startsWith(`${page.href}/`);
}

/** ID pasien dari alamat /pasien/<id>, atau null. */
export function patientIdFrom(pathname: string): string | null {
  const match = /^\/pasien\/([^/]+)$/.exec(pathname);
  return match ? decodeURIComponent(match[1]) : null;
}
