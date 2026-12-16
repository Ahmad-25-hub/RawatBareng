/** Kode galat yang dikirim ke aplikasi. Aplikasi memakai kode, bukan pesan. */
export type KodeGalat =
  | 'MASUKAN_TIDAK_VALID'
  | 'TIDAK_MASUK'
  | 'KONFIGURASI'
  | 'KUOTA_HABIS'
  | 'AI_SIBUK'
  | 'WAKTU_HABIS'
  | 'AI_DIBLOKIR'
  | 'JAWABAN_TIDAK_VALID'
  | 'AI_GAGAL';

export class GalatAI extends Error {
  kode: KodeGalat;

  constructor(kode: KodeGalat, pesan: string) {
    super(pesan);
    this.name = 'GalatAI';
    this.kode = kode;
  }
}

export const STATUS_HTTP: Record<KodeGalat, number> = {
  MASUKAN_TIDAK_VALID: 400,
  TIDAK_MASUK: 401,
  KONFIGURASI: 500,
  KUOTA_HABIS: 429,
  AI_SIBUK: 503,
  WAKTU_HABIS: 504,
  AI_DIBLOKIR: 422,
  JAWABAN_TIDAK_VALID: 502,
  AI_GAGAL: 502,
};

/** Pesan yang aman ditampilkan ke pengguna. Semua fitur tetap bisa diisi manual. */
export const PESAN_PENGGUNA: Record<KodeGalat, string> = {
  MASUKAN_TIDAK_VALID: 'Data yang dikirim belum lengkap.',
  TIDAK_MASUK: 'Silakan masuk ke akun dulu.',
  KONFIGURASI: 'Fitur AI belum diatur di server.',
  KUOTA_HABIS: 'Kuota AI hari ini sudah habis. Silakan isi secara manual.',
  AI_SIBUK: 'AI sedang sibuk. Coba lagi sebentar lagi, atau isi secara manual.',
  WAKTU_HABIS: 'AI terlalu lama menjawab. Coba lagi, atau isi secara manual.',
  AI_DIBLOKIR: 'AI tidak bisa memproses permintaan ini. Silakan isi secara manual.',
  JAWABAN_TIDAK_VALID: 'Jawaban AI tidak bisa dibaca. Coba lagi, atau isi secara manual.',
  AI_GAGAL: 'Fitur AI sedang bermasalah. Silakan isi secara manual.',
};
