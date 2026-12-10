"use client";

import type { LucideIcon } from "lucide-react";
import { X } from "lucide-react";
import { useEffect, useId, useRef, type ReactNode } from "react";
import { iconButtonClass, IconTile, type Tone } from "@/components/ui";

/**
 * Jendela dialog di tengah layar (elemen <dialog> bawaan browser, jadi fokus
 * dan tombol Esc sudah diurus browser). Isinya baru dibuat saat dibuka,
 * sehingga isian selalu kosong setiap kali dialog dibuka lagi.
 */
export function Dialog({
  open,
  onClose,
  title,
  description,
  icon,
  tone = "primary",
  busy = false,
  children,
}: {
  open: boolean;
  onClose: () => void;
  title: string;
  description?: ReactNode;
  icon: LucideIcon;
  tone?: Tone;
  /** Selama permintaan berjalan, dialog tidak bisa ditutup. */
  busy?: boolean;
  children: ReactNode;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const titleId = useId();

  useEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    if (open && !dialog.open) dialog.showModal();
    if (!open && dialog.open) dialog.close();
  }, [open]);

  return (
    <dialog
      ref={ref}
      aria-labelledby={titleId}
      onClose={onClose}
      onCancel={(event) => {
        if (busy) event.preventDefault();
      }}
      onClick={(event) => {
        // Klik di luar kotak dialog (latar gelap) menutup dialog.
        if (event.target === event.currentTarget && !busy) onClose();
      }}
      className="m-auto w-[calc(100%-32px)] max-w-[460px] rounded-[20px] border border-line bg-white p-0 text-ink shadow-float backdrop:bg-ink/35 backdrop:backdrop-blur-[2px] open:animate-enter backdrop:open:animate-fade-in"
    >
      {open && (
        <div className="p-6">
          <div className="flex items-start gap-3.5">
            <IconTile icon={icon} tone={tone} size={42} />
            <div className="min-w-0 flex-1 pt-0.5">
              <h2 id={titleId} className="text-[17px] leading-snug font-extrabold tracking-[-0.01em]">
                {title}
              </h2>
              {description && <div className="mt-1 text-[13.5px] leading-relaxed text-muted">{description}</div>}
            </div>
            <button
              type="button"
              onClick={onClose}
              disabled={busy}
              aria-label="Tutup"
              className={iconButtonClass("-mt-1 -mr-2")}
            >
              <X className="size-[19px]" />
            </button>
          </div>
          <div className="mt-5">{children}</div>
        </div>
      )}
    </dialog>
  );
}
