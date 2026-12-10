import type { PatientDetail } from "./patient";
import type { PatientRemote } from "./patient-remote";

export const patientLoadError = "Data pasien belum bisa dimuat. Periksa koneksi internet lalu coba lagi.";

export interface PatientDetailState {
  loading: boolean;
  error: string | null;
  /** null berarti belum pernah berhasil dimuat. */
  updatedAt: Date | null;
  /** null berarti pasien tidak tertaut ke klinik ini (ditampilkan sebagai tidak ditemukan). */
  data: PatientDetail | null;
}

const INITIAL: PatientDetailState = { loading: false, error: null, updatedAt: null, data: null };

/**
 * Menyimpan data detail pasien dan memuatnya ulang saat diminta, atau
 * otomatis saat pasien mengubah datanya dari HP (Supabase Realtime, K7).
 */
export class PatientDetailStore {
  private state = INITIAL;
  private readonly listeners = new Set<() => void>();
  private active = false;
  private again = false;
  private stopWatching: (() => void) | null = null;
  private debounce: ReturnType<typeof setTimeout> | null = null;

  constructor(
    private readonly clinicId: string,
    private readonly patientId: string,
    private readonly remote: PatientRemote,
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
    this.stopWatching ??= this.remote.watch(this.clinicId, this.patientId, this.refreshSoon);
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
      const data = await this.remote.fetchDetail(this.patientId, this.clinicId, this.clock());
      this.set({ loading: false, error: null, updatedAt: this.clock(), data });
    } catch (error) {
      console.error("Gagal memuat detail pasien:", error);
      this.set({ loading: false, error: patientLoadError });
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

  private set(patch: Partial<PatientDetailState>) {
    this.state = { ...this.state, ...patch };
    for (const listener of this.listeners) listener();
  }
}
