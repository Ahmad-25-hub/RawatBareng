import { weekOf, weekRange } from "./agenda";
import type { ControlVisit } from "./types";
import type { VisitsRemote } from "./visits-remote";

export const agendaLoadError = "Agenda belum bisa dimuat. Periksa koneksi internet lalu coba lagi.";

/** Keadaan saat dirender di server, sebelum data pertama dimuat. */
const SSR_STATE: AgendaState = {
  weekStart: weekOf(new Date()),
  loading: false,
  error: null,
  updatedAt: null,
  visits: [],
};

export interface AgendaState {
  weekStart: Date;
  loading: boolean;
  error: string | null;
  /** null berarti pekan ini belum pernah berhasil dimuat. */
  updatedAt: Date | null;
  visits: ControlVisit[];
}

/**
 * Jadwal kontrol untuk pekan yang sedang dibuka di halaman /jadwal-kontrol.
 *
 * Dimuat ulang setelah formulir menyimpan perubahan, lewat tombol "Muat
 * ulang", dan otomatis saat jadwal berubah dari HP pasien (Supabase Realtime,
 * K7).
 */
export class AgendaStore {
  private state: AgendaState;
  private readonly listeners = new Set<() => void>();
  private active = false;
  private again = false;
  private stopWatching: (() => void) | null = null;
  private debounce: ReturnType<typeof setTimeout> | null = null;

  constructor(
    private readonly clinicId: string,
    private readonly remote: VisitsRemote,
    private readonly clock: () => Date = () => new Date(),
  ) {
    this.state = { weekStart: weekOf(this.clock()), loading: false, error: null, updatedAt: null, visits: [] };
  }

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };

  getSnapshot = () => this.state;

  getServerSnapshot = () => SSR_STATE;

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

  stop() {
    this.active = false;
    if (this.debounce) clearTimeout(this.debounce);
    this.debounce = null;
    this.stopWatching?.();
    this.stopWatching = null;
  }

  /** Pindah pekan lalu muat ulang. */
  async goToWeek(weekStart: Date): Promise<void> {
    this.set({ weekStart, visits: [], updatedAt: null, error: null });
    await this.refresh();
  }

  async refresh(): Promise<void> {
    if (!this.active) return;
    if (this.state.loading) {
      this.again = true;
      return;
    }
    this.set({ loading: true });

    try {
      const { from, to } = weekRange(this.state.weekStart);
      const visits = await this.remote.fetchRange(from, to);
      this.set({ loading: false, error: null, updatedAt: this.clock(), visits });
    } catch (error) {
      console.error("Gagal memuat agenda kontrol:", error);
      this.set({ loading: false, error: agendaLoadError });
    }

    if (this.again && this.active) {
      this.again = false;
      await this.refresh();
    }
  }

  private set(patch: Partial<AgendaState>) {
    this.state = { ...this.state, ...patch };
    for (const listener of this.listeners) listener();
  }
}
