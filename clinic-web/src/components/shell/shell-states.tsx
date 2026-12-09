import { CloudOff, LogOut } from "lucide-react";
import { Brand, buttonClass, Card, Skeleton } from "@/components/ui";
import { RetryButton } from "./retry-button";

/** Ditampilkan selama akun dan klinik diperiksa di server. */
export function ShellSkeleton() {
  return (
    <div className="flex h-dvh overflow-hidden bg-canvas" aria-busy aria-label="Memuat dashboard">
      <aside className="hidden w-[76px] shrink-0 flex-col items-center gap-6 px-3.5 pt-[18px] rail:flex wide:w-64 wide:items-stretch">
        <Skeleton className="h-[34px] w-[34px] rounded-[10px] wide:w-40" />
        <Skeleton className="h-10 w-10 rounded-xl wide:h-[58px] wide:w-full" />
        <div className="flex w-full flex-col items-center gap-2 wide:items-stretch">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} className="h-10 w-10 rounded-[10px] wide:w-full" />
          ))}
        </div>
      </aside>
      <div className="flex min-w-0 flex-1 flex-col rail:py-2.5 rail:pr-2.5">
        <div className="flex min-h-0 flex-1 flex-col overflow-hidden bg-sheet rail:rounded-2xl rail:border rail:border-line rail:shadow-card">
          <div className="flex h-[60px] shrink-0 items-center border-b border-line px-6">
            <Skeleton className="h-3.5 w-56" />
          </div>
          <div className="mx-auto w-full max-w-[1320px] px-5 py-7 rail:px-8">
            <Skeleton className="h-7 w-72" />
            <Skeleton className="mt-3 h-3.5 w-96 max-w-full" />
            <div className="mt-8 grid gap-5 sm:grid-cols-2 wide:grid-cols-4">
              {[0, 1, 2, 3].map((i) => (
                <Card key={i} className="h-[150px]" />
              ))}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

/**
 * Akun dan klinik gagal dimuat, biasanya karena jaringan. Sesi tidak
 * dihapus, jadi cukup dicoba lagi.
 */
export function AccessError({ message }: { message: string }) {
  return (
    <main className="flex min-h-dvh items-center justify-center bg-canvas p-6">
      <Card className="w-full max-w-[440px] p-8 text-center">
        <div className="flex justify-center">
          <Brand />
        </div>
        <span className="mx-auto mt-8 flex size-12 items-center justify-center rounded-2xl border border-line bg-sheet text-muted">
          <CloudOff className="size-6" />
        </span>
        <h1 className="mt-4 text-lg font-extrabold tracking-[-0.01em]">Data akun belum bisa dimuat</h1>
        <p className="mt-1.5 text-sm leading-relaxed text-muted">{message}</p>
        <div className="mt-6 flex flex-wrap justify-center gap-2.5">
          <form action="/keluar" method="post">
            <button type="submit" className={buttonClass("outline")}>
              <LogOut className="size-[18px]" />
              Keluar
            </button>
          </form>
          <RetryButton />
        </div>
      </Card>
    </main>
  );
}
