import { EMPTY_OVERVIEW, loadOverview, type OverviewData } from "./overview";
import type { OverviewRemote } from "./remote";

export const loadError = "Data belum bisa dimuat. Periksa koneksi internet lalu coba lagi.";

export interface OverviewState {
  loading: boolean;
  error: string | null;
  /** Waktu data terakhir berhasil dimuat. null berarti belum pernah. */
  updatedAt: Date | null;
  data: OverviewData;
}

const INITIAL: OverviewState = { loading: false, error: null, updatedAt: null, data: EMPTY_OVERVIEW };

/**
 * Menyimpan data beranda dan memuatnya ulang otomatis setiap ada perubahan
 * di server (Supabase Realtime), misalnya saat pasien mencatat tensi dari HP.
 *
 * Bentuknya cocok untuk `useSyncExternalStore`, dan bisa diuji tanpa React.
 */
export class OverviewStore {
  private state = INITIAL;
  private readonly listeners = new Set<() => void>();
  private stopWatching: (() => void) | null = null;
  private debounce: ReturnType<typeof setTimeout> | null = null;
  private again = false;
  private active = false;

  constructor(
    private readonly clinicId: string,
    private readonly remote: OverviewRemote,
    private readonly clock: () => Date = () => new Date(),
  ) {}

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };

  getSnapshot = () => this.state;

  getServerSnapshot = () => INITIAL;

  start(): Promise<void> {
    this.active = true;
    this.stopWatching ??= this.remote.watch(this.clinicId, this.refreshSoon);
    return this.refresh();
  }

  /** Beberapa perubahan yang datang berdekatan cukup dimuat sekali. */
  private refreshSoon = () => {
    if (this.debounce) clearTimeout(this.debounce);
    this.debounce = setTimeout(() => void this.refresh(), 600);
  };

  async refresh(): Promise<void> {
    if (!this.active) return;
    if (this.state.loading) {
      this.again = true;
      return;
    }
    this.set({ loading: true });

    try {
      const data = await loadOverview(this.remote, this.clinicId, this.clock());
      this.set({ loading: false, error: null, updatedAt: this.clock(), data });
    } catch (error) {
      console.error("Gagal memuat dashboard klinik:", error);
      // Data terakhir tetap ditampilkan, ditambah pesan kesalahan.
      this.set({ loading: false, error: loadError });
    }

    if (this.again && this.active) {
      this.again = false;
      await this.refresh();
    }
  }

  stop() {
    this.active = false;
    if (this.debounce) clearTimeout(this.debounce);
    this.debounce = null;
    this.stopWatching?.();
    this.stopWatching = null;
  }

  private set(patch: Partial<OverviewState>) {
    this.state = { ...this.state, ...patch };
    for (const listener of this.listeners) listener();
  }
}
