import Link from "next/link";
import { Compass } from "lucide-react";
import { Brand, buttonClass, Card } from "@/components/ui";

export default function NotFound() {
  return (
    <main className="flex min-h-dvh items-center justify-center bg-canvas p-6">
      <Card className="w-full max-w-[420px] p-8 text-center">
        <div className="flex justify-center">
          <Brand />
        </div>
        <span className="mx-auto mt-8 flex size-12 items-center justify-center rounded-2xl border border-line bg-sheet text-muted">
          <Compass className="size-6" />
        </span>
        <h1 className="mt-4 text-lg font-extrabold tracking-[-0.01em]">Halaman tidak ditemukan</h1>
        <p className="mt-1.5 text-sm leading-relaxed text-muted">Alamatnya mungkin salah ketik atau halamannya sudah dipindah.</p>
        <Link href="/" className={buttonClass("primary", "md", "mt-6")}>
          Ke beranda
        </Link>
      </Card>
    </main>
  );
}
