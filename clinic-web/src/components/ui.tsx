import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import { ArrowRight, CircleExclamationPoint, HeartHandshake } from "lucide-react";
import type { ComponentProps, CSSProperties, ReactNode } from "react";
import { initialsOf } from "@/lib/format";

// Komponen dasar dashboard klinik. Tanpa hook, jadi bisa dipakai di Server
// Component maupun Client Component.

export function cn(...classes: (string | false | null | undefined)[]): string {
  return classes.filter(Boolean).join(" ");
}

// ---------------------------------------------------------------------------
// Warna
// ---------------------------------------------------------------------------

export type Tone = "primary" | "ok" | "warn" | "danger" | "info" | "magenta" | "muted";

/** Nama kelas ditulis utuh supaya terbaca Tailwind. */
const TONES: Record<Tone, { text: string; soft: string; solid: string }> = {
  primary: { text: "text-primary", soft: "bg-primary/10", solid: "bg-primary" },
  ok: { text: "text-ok", soft: "bg-ok/10", solid: "bg-ok" },
  warn: { text: "text-warn", soft: "bg-warn/10", solid: "bg-warn" },
  danger: { text: "text-danger", soft: "bg-danger/10", solid: "bg-danger" },
  info: { text: "text-info", soft: "bg-info/10", solid: "bg-info" },
  magenta: { text: "text-magenta", soft: "bg-magenta/10", solid: "bg-magenta" },
  muted: { text: "text-muted", soft: "bg-ghost", solid: "bg-muted" },
};

export const toneText = (tone: Tone) => TONES[tone].text;
export const toneSoft = (tone: Tone) => TONES[tone].soft;
export const toneSolid = (tone: Tone) => TONES[tone].solid;

// ---------------------------------------------------------------------------
// Tombol
// ---------------------------------------------------------------------------

type ButtonVariant = "primary" | "outline" | "ghost" | "danger";
type ButtonSize = "sm" | "md" | "lg";

const BUTTON_VARIANTS: Record<ButtonVariant, string> = {
  primary:
    "bg-primary text-white shadow-button hover:bg-primary-dark active:translate-y-px disabled:bg-primary/60 disabled:shadow-none",
  outline:
    "border border-line-strong bg-white text-ink shadow-card hover:border-faint hover:bg-sheet active:translate-y-px",
  ghost: "text-ink-soft hover:bg-ink/[0.045] hover:text-ink",
  danger: "bg-danger text-white hover:bg-danger-ink active:translate-y-px disabled:bg-danger/60",
};

const BUTTON_SIZES: Record<ButtonSize, string> = {
  sm: "h-9 gap-1.5 rounded-lg px-3 text-[13px]",
  md: "h-11 gap-2 rounded-xl px-4 text-sm",
  lg: "h-[50px] gap-2 rounded-xl px-5 text-[15px]",
};

export function buttonClass(variant: ButtonVariant = "primary", size: ButtonSize = "md", extra?: string) {
  return cn(
    "inline-flex shrink-0 items-center justify-center font-bold whitespace-nowrap transition-[background-color,border-color,color,transform,box-shadow] duration-150 disabled:cursor-not-allowed",
    BUTTON_VARIANTS[variant],
    BUTTON_SIZES[size],
    extra,
  );
}

/** Tombol ikon bulat kecil, misalnya "Muat ulang" di baris atas. */
export function iconButtonClass(extra?: string) {
  return cn(
    "inline-flex size-9 shrink-0 items-center justify-center rounded-full text-ink-soft transition-colors hover:bg-ink/[0.05] hover:text-ink disabled:opacity-50",
    extra,
  );
}

// ---------------------------------------------------------------------------
// Kartu dan panel
// ---------------------------------------------------------------------------

const CARD = "rounded-2xl border border-line bg-white shadow-card";

/** Kartu putih bergaris tipis: dasar semua kartu di dashboard. */
export function Card({ className, ...props }: ComponentProps<"div">) {
  return <div className={cn(CARD, className)} {...props} />;
}

/** Kartu yang bisa diklik dan membuka halaman lain. */
export function CardLink({ className, ...props }: ComponentProps<typeof Link>) {
  return (
    <Link
      className={cn(
        CARD,
        "block transition-[border-color,box-shadow,transform] duration-200 hover:-translate-y-px hover:border-line-strong hover:shadow-float",
        className,
      )}
      {...props}
    />
  );
}

/** Kartu berjudul untuk satu bagian dashboard. */
export function Panel({
  title,
  subtitle,
  badge,
  action,
  children,
  className,
  bodyClassName,
}: {
  title: string;
  subtitle?: ReactNode;
  badge?: ReactNode;
  action?: ReactNode;
  children: ReactNode;
  className?: string;
  bodyClassName?: string;
}) {
  return (
    <section className={cn(CARD, "flex min-w-0 flex-col", className)}>
      <header className="flex items-start gap-2 pt-[18px] pr-3.5 pl-5">
        <div className="min-w-0 flex-1">
          <div className="flex flex-wrap items-center gap-x-2.5 gap-y-1.5">
            <h2 className="text-[15.5px] font-extrabold tracking-[-0.01em]">{title}</h2>
            {badge}
          </div>
          {subtitle && <p className="mt-1 text-[13px] leading-snug text-muted">{subtitle}</p>}
        </div>
        {action}
      </header>
      <div className={cn("flex-1 px-2 pt-2.5 pb-2", bodyClassName)}>{children}</div>
    </section>
  );
}

/** Tautan kecil di pojok kanan panel, misalnya "Lihat agenda". */
export function PanelLink({ href, children }: { href: string; children: ReactNode }) {
  return (
    <Link
      href={href}
      className="group inline-flex h-[34px] shrink-0 items-center gap-1 rounded-lg px-2.5 text-[13px] font-bold text-primary transition-colors hover:bg-primary/[0.07]"
    >
      {children}
      <ArrowRight className="size-[15px] transition-transform group-hover:translate-x-0.5" />
    </Link>
  );
}

// ---------------------------------------------------------------------------
// Label, ikon, dan avatar
// ---------------------------------------------------------------------------

/** Label kecil berwarna, misalnya "Tinggi" atau "Menunggu". */
export function Pill({
  tone,
  icon: Icon,
  dot = false,
  children,
  className,
}: {
  tone: Tone;
  icon?: LucideIcon;
  dot?: boolean;
  children: ReactNode;
  className?: string;
}) {
  return (
    <span
      className={cn(
        "inline-flex max-w-full min-w-0 items-center gap-1.5 rounded-full px-2 py-[3px] text-[11.5px] leading-[1.35] font-bold",
        toneSoft(tone),
        toneText(tone),
        className,
      )}
    >
      {dot && <span className={cn("size-1.5 shrink-0 rounded-full", toneSolid(tone))} />}
      {Icon && <Icon className="-mr-0.5 size-[13px] shrink-0" strokeWidth={2.4} />}
      <span className="truncate">{children}</span>
    </span>
  );
}

/** Ikon di dalam kotak bersudut bulat berwarna lembut. */
export function IconTile({ icon: Icon, tone, size = 36 }: { icon: LucideIcon; tone: Tone; size?: number }) {
  return (
    <span
      className={cn("inline-flex shrink-0 items-center justify-center", toneSoft(tone), toneText(tone))}
      style={{ width: size, height: size, borderRadius: size * 0.3 }}
    >
      <Icon style={{ width: size * 0.5, height: size * 0.5 }} strokeWidth={2.1} />
    </span>
  );
}

const AVATAR_GRADIENTS = [
  ["#B79CFF", "#7C5CFC"],
  ["#FFC08A", "#FF7E8A"],
  ["#7FE3C8", "#3FA4F0"],
  ["#FFA8D5", "#B57BFF"],
];

/** Warna dipilih dari nama, jadi orang yang sama selalu dapat warna yang sama. */
function gradientFor(name: string) {
  let total = 0;
  for (let i = 0; i < name.length; i++) total += name.charCodeAt(i);
  return AVATAR_GRADIENTS[total % AVATAR_GRADIENTS.length];
}

/** Lingkaran inisial, sama dengan avatar di aplikasi HP. */
export function Avatar({ name, size = 36, className }: { name: string; size?: number; className?: string }) {
  const [from, to] = gradientFor(name);
  const style: CSSProperties = {
    width: size,
    height: size,
    fontSize: size * 0.36,
    backgroundImage: `linear-gradient(135deg, ${from}, ${to})`,
  };
  return (
    <span
      aria-hidden
      className={cn("inline-flex shrink-0 items-center justify-center rounded-full font-extrabold text-white", className)}
      style={style}
    >
      {initialsOf(name)}
    </span>
  );
}

/** Logo RawatBareng untuk dashboard klinik. */
export function Brand({ onDark = false, compact = false, size = 17 }: { onDark?: boolean; compact?: boolean; size?: number }) {
  const mark = (
    <span
      className={cn(
        "inline-flex shrink-0 items-center justify-center text-white",
        onDark
          ? "border border-white/20 bg-white/12"
          : "bg-[linear-gradient(135deg,#9c82ff,#7c5cfc_55%,#5a3be6)] shadow-[inset_0_1px_0_rgb(255_255_255/0.25)]",
      )}
      style={{ width: size * 2, height: size * 2, borderRadius: size * 0.6 }}
    >
      <HeartHandshake style={{ width: size * 1.1, height: size * 1.1 }} strokeWidth={2.2} />
    </span>
  );
  if (compact) return mark;

  return (
    <span className="inline-flex items-center" style={{ gap: size * 0.6 }}>
      {mark}
      <span className="font-extrabold tracking-[-0.02em] whitespace-nowrap" style={{ fontSize: size }}>
        <span className={onDark ? "text-white" : "text-ink"}>Rawat</span>
        <span className={onDark ? "text-primary-light" : "text-primary"}>Bareng</span>
      </span>
      <span
        className={cn(
          "rounded-md px-[7px] py-0.5 font-extrabold tracking-[0.01em]",
          onDark ? "bg-white/12 text-white" : "bg-primary-soft text-primary",
        )}
        style={{ fontSize: size * 0.62 }}
      >
        Klinik
      </span>
    </span>
  );
}

// ---------------------------------------------------------------------------
// Memuat, kosong, dan gagal
// ---------------------------------------------------------------------------

/** Kotak abu-abu yang berdenyut, ditampilkan selama data dimuat. */
export function Skeleton({ className, style }: { className?: string; style?: CSSProperties }) {
  // Sudut bawaan hanya dipakai jika className tidak menentukan sendiri.
  const rounded = className?.includes("rounded") ? null : "rounded-md";
  return <span aria-hidden className={cn("block animate-pulse bg-ghost", rounded, className)} style={style} />;
}

/** Isi kosong di dalam panel: ikon, judul, dan penjelasan singkat. */
export function EmptyState({
  icon: Icon,
  title,
  message,
  action,
}: {
  icon: LucideIcon;
  title: string;
  message: ReactNode;
  action?: ReactNode;
}) {
  return (
    <div className="flex flex-col items-center px-5 py-7 text-center">
      <span className="inline-flex size-11 items-center justify-center rounded-xl border border-line bg-sheet text-muted">
        <Icon className="size-[22px]" />
      </span>
      <p className="mt-3 text-[14.5px] font-bold">{title}</p>
      <p className="mt-1 max-w-80 text-[13px] leading-relaxed text-muted">{message}</p>
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}

/** Kotak pesan kesalahan berwarna merah. */
export function ErrorBanner({ children }: { children: ReactNode }) {
  return (
    <div role="alert" className="flex gap-2.5 rounded-xl border border-danger/25 bg-danger/[0.07] py-[11px] pr-3.5 pl-3">
      <CircleExclamationPoint className="mt-px size-[18px] shrink-0 text-danger" />
      <p className="text-[13.5px] leading-relaxed font-semibold text-danger-ink">{children}</p>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Grafik kecil dan penanda
// ---------------------------------------------------------------------------

/**
 * Grafik batang mini, misalnya jumlah catatan per hari selama seminggu.
 * Batang terakhir (hari ini) diberi warna penuh.
 */
export function MiniBars({ values, tone, label }: { values: number[]; tone: Tone; label: string }) {
  const highest = Math.max(0, ...values);
  return (
    <span role="img" aria-label={label} className="flex h-[34px] w-[86px] items-end gap-1">
      {values.map((value, i) => (
        <span
          key={i}
          className={cn("flex-1 rounded-[3px]", toneSolid(tone), i < values.length - 1 && "opacity-30")}
          style={{ height: highest === 0 ? 3 : Math.max(3, (34 * value) / highest) }}
        />
      ))}
    </span>
  );
}

/** Titik status yang berdenyut, misalnya penanda data tersambung langsung. */
export function PulseDot({ tone, live = true }: { tone: Tone; live?: boolean }) {
  return (
    <span className="relative inline-flex size-4 items-center justify-center">
      {live && <span className={cn("absolute size-[7px] animate-ping-soft rounded-full", toneSolid(tone))} />}
      <span className={cn("relative size-[7px] rounded-full", toneSolid(tone))} />
    </span>
  );
}

// ---------------------------------------------------------------------------
// Tata letak halaman
// ---------------------------------------------------------------------------

/**
 * Isi halaman dengan lebar maksimum 1320 px. Bagian dalamnya menjadi
 * container query, jadi kartu menyesuaikan lebar isi, bukan lebar layar.
 */
export function PageContainer({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <div className="px-5 py-7 @min-[900px]:px-8">
      <div className={cn("@container mx-auto w-full max-w-[1320px]", className)}>{children}</div>
    </div>
  );
}

/** Judul halaman, penjelasan singkat, dan tombol di kanan. */
export function PageHeader({
  title,
  description,
  actions,
}: {
  title: ReactNode;
  description: ReactNode;
  actions?: ReactNode;
}) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-4">
      <div className="min-w-0">
        <h1 className="text-[26px] leading-tight font-extrabold tracking-[-0.027em]">{title}</h1>
        <p className="mt-1 text-[14.5px] text-muted">{description}</p>
      </div>
      {actions && <div className="flex flex-wrap gap-2.5">{actions}</div>}
    </div>
  );
}
