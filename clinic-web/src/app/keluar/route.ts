import { NextResponse, type NextRequest } from "next/server";
import { isRejectReason } from "@/lib/auth/messages";
import { hasSupabaseConfig } from "@/lib/config";
import { clearAuthCookies, createServerSupabase } from "@/lib/supabase/server";

/**
 * Mengakhiri sesi lalu kembali ke /masuk.
 *
 * POST: tombol "Keluar" di menu akun.
 * GET: dipakai layout dashboard saat sesi yang tersimpan ternyata bukan akun
 * klinik; alasannya diteruskan supaya layar masuk bisa menjelaskan.
 */
export async function POST(request: NextRequest) {
  return signOutAndRedirect(request);
}

export async function GET(request: NextRequest) {
  return signOutAndRedirect(request);
}

async function signOutAndRedirect(request: NextRequest) {
  if (hasSupabaseConfig) {
    const supabase = await createServerSupabase();
    const { error } = await supabase.auth.signOut();
    // Gagal menghubungi server: cookie tetap dihapus supaya tidak berputar
    // antara dashboard dan layar masuk.
    if (error) await clearAuthCookies();
  }

  const target = new URL("/masuk", request.url);
  const reason = request.nextUrl.searchParams.get("alasan");
  if (isRejectReason(reason)) target.searchParams.set("alasan", reason);
  return NextResponse.redirect(target, 303);
}
