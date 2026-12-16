/**
 * Memastikan pemanggil adalah pengguna yang sudah masuk.
 *
 * Pemeriksaan JWT bawaan Supabase juga meloloskan permintaan yang hanya
 * membawa publishable key. Kunci itu ada di dalam APK, jadi tanpa pemeriksaan
 * ini siapa pun bisa menghabiskan kuota AI. Di sini token pengguna dicek ke
 * Supabase Auth: hanya sesi login yang masih berlaku yang diterima.
 */
export type PeriksaPengguna = (authorization: string | null) => Promise<string | null>;

export function buatPeriksaPengguna(opsi: {
  supabaseUrl: string;
  apikey: string;
  fetch: typeof fetch;
}): PeriksaPengguna {
  return async (authorization) => {
    if (!authorization?.startsWith('Bearer ') || !opsi.supabaseUrl || !opsi.apikey) return null;
    try {
      const res = await opsi.fetch(`${opsi.supabaseUrl}/auth/v1/user`, {
        headers: { apikey: opsi.apikey, authorization },
        signal: AbortSignal.timeout(10_000),
      });
      if (!res.ok) return null;
      const pengguna = await res.json();
      return typeof pengguna?.id === 'string' ? pengguna.id : null;
    } catch {
      return null;
    }
  };
}

/**
 * Kunci publik proyek dari variabel yang otomatis tersedia di Edge Function:
 * SUPABASE_PUBLISHABLE_KEYS (JSON, kunci baru) atau SUPABASE_ANON_KEY (lama).
 */
export function kunciPublik(publishableKeysJson: string | undefined, anonKey: string | undefined): string {
  try {
    const kunci = JSON.parse(publishableKeysJson ?? '{}');
    if (typeof kunci?.default === 'string') return kunci.default;
    const pertama = Object.values(kunci ?? {}).find((k) => typeof k === 'string');
    if (typeof pertama === 'string') return pertama;
  } catch {
    // Bukan JSON: pakai kunci lama di bawah.
  }
  return anonKey ?? '';
}
