import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import type { NextConfig } from "next";

/**
 * Nilai dari `RawatBareng/.env` (file milik aplikasi HP).
 *
 * Next.js hanya membaca `.env` di dalam folder `clinic-web`, sedangkan PM
 * menaruh kredensial di akar repo. Membacanya di sini membuat satu file `.env`
 * cukup untuk HP dan dashboard, tanpa menyalin kunci ke kode.
 */
function parentEnv(): Record<string, string> {
  try {
    const text = readFileSync(resolve(process.cwd(), "..", ".env"), "utf8");
    const values: Record<string, string> = {};
    for (const raw of text.split(/\r?\n/)) {
      const line = raw.trim();
      if (!line || line.startsWith("#")) continue;
      const index = line.indexOf("=");
      if (index < 1) continue;
      const key = line.slice(0, index).trim();
      const value = line
        .slice(index + 1)
        .trim()
        .replace(/^(['"])(.*)\1$/, "$2");
      values[key] = value;
    }
    return values;
  } catch {
    return {};
  }
}

const fileEnv = parentEnv();
const first = (...values: (string | undefined)[]) => values.find((value) => value && value.trim() !== "") ?? "";

// Vercel: isi NEXT_PUBLIC_SUPABASE_URL dan NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY.
// Lokal: cukup SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY di RawatBareng/.env.
const supabaseUrl = first(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_URL,
  fileEnv.NEXT_PUBLIC_SUPABASE_URL,
  fileEnv.SUPABASE_URL,
);
const supabaseKey = first(
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  process.env.SUPABASE_PUBLISHABLE_KEY,
  fileEnv.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  fileEnv.SUPABASE_PUBLISHABLE_KEY,
);

const nextConfig: NextConfig = {
  cacheComponents: true,
  partialPrefetching: true,
  env: {
    NEXT_PUBLIC_SUPABASE_URL: supabaseUrl,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: supabaseKey,
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
