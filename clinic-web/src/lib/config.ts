// Alamat dan kunci publik Supabase, sama dengan `.env` aplikasi HP.
// Kunci publishable aman dikirim ke browser: batas data dijaga RLS.

export const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
export const supabaseKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";

export const hasSupabaseConfig = supabaseUrl !== "" && supabaseKey !== "";
