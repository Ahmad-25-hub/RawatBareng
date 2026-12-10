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
 * Menyimpan data detail pasien dan memuatnya ulang saat diminta.
 *
 * Sengaja tanpa langganan Realtime: pembaruan langsung (K7) dikerjakan
 * terpisah. Struktur ini sudah siap ditambah `watch()` seperti OverviewStore.
 */
export class PatientDetailStore {
  private state = INITIAL;
  private readonly listeners = new Set<() => void>();
  private active = false;
  private again = false;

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
    return this.refresh();
  }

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
  }

  private set(patch: Partial<PatientDetailState>) {
    this.state = { ...this.state, ...patch };
    for (const listener of this.listeners) listener();
  }
}
