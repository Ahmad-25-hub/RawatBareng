import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { hasSupabaseConfig, supabaseKey, supabaseUrl } from "@/lib/config";

/** Halaman yang boleh dibuka tanpa masuk. */
const PUBLIC_PATHS = ["/masuk", "/keluar"];

/**
 * Berjalan sebelum setiap halaman: memperbarui token sesi Supabase di cookie,
 * lalu mengarahkan pengunjung yang belum masuk ke /masuk.
 *
 * Ini hanya pemeriksaan cepat. Peran klinik diperiksa lagi di layout
 * dashboard, dan batas data tetap dijaga RLS di database.
 */
export async function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  const isPublic = PUBLIC_PATHS.includes(pathname);
  if (!hasSupabaseConfig) {
    return isPublic ? NextResponse.next() : NextResponse.redirect(new URL("/masuk", request.url));
  }

  let response = NextResponse.next({ request });
  const supabase = createServerClient(supabaseUrl, supabaseKey, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(cookiesToSet, headers) {
        for (const { name, value } of cookiesToSet) request.cookies.set(name, value);
        response = NextResponse.next({ request });
        for (const { name, value, options } of cookiesToSet) response.cookies.set(name, value, options);
        for (const [key, value] of Object.entries(headers ?? {})) response.headers.set(key, value);
      },
    },
  });

  // getClaims memeriksa tanda tangan token, tidak sekadar membaca cookie.
  const { data } = await supabase.auth.getClaims();
  const signedIn = Boolean(data?.claims?.sub);

  if (!signedIn && !isPublic) return redirectWithCookies(request, response, "/masuk");
  if (signedIn && pathname === "/masuk") return redirectWithCookies(request, response, "/");
  return response;
}

/** Pengalihan yang tetap membawa cookie sesi yang baru diperbarui. */
function redirectWithCookies(request: NextRequest, from: NextResponse, path: string) {
  const redirect = NextResponse.redirect(new URL(path, request.url));
  for (const cookie of from.cookies.getAll()) redirect.cookies.set(cookie);
  redirect.headers.set("Cache-Control", "private, no-store");
  return redirect;
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico|icon.svg|.*\.(?:svg|png|jpg|jpeg|gif|webp|ico)$).*)"],
};
