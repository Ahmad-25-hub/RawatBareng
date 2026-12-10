// Alamat dan kunci publik Supabase.
//
// PM mengisi `RawatBareng/.env` dengan nama SUPABASE_URL dan
// SUPABASE_PUBLISHABLE_KEY (nama yang sama dipakai aplikasi HP).
// `next.config.ts` memetakannya menjadi NEXT_PUBLIC_* saat build/dev, dan
// di Vercel kedua variabel NEXT_PUBLIC_* itu yang diisi langsung. Urutan
// pembacaan di bawah ini mengikuti keduanya.

function read(value: string | undefined): string {
  const trimmed = value?.trim();
  return trimmed ? trimmed : "";
}

export const supabaseUrl = read(process.env.NEXT_PUBLIC_SUPABASE_URL) || read(process.env.SUPABASE_URL);
export const supabaseKey =
  read(process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY) || read(process.env.SUPABASE_PUBLISHABLE_KEY);

export const hasSupabaseConfig = supabaseUrl !== "" && supabaseKey !== "";
