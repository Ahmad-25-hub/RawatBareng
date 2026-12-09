"use client";

import { useRouter } from "next/navigation";
import { RotateCw } from "lucide-react";
import { useTransition } from "react";
import { buttonClass, cn } from "@/components/ui";

/** Memeriksa ulang akun di server tanpa memuat ulang seluruh halaman. */
export function RetryButton() {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  return (
    <button
      type="button"
      disabled={pending}
      onClick={() => startTransition(() => router.refresh())}
      className={buttonClass("primary")}
    >
      <RotateCw className={cn("size-[18px]", pending && "animate-spin")} />
      Coba lagi
    </button>
  );
}
