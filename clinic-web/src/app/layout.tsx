import type { Metadata, Viewport } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";
import "./globals.css";

const jakarta = Plus_Jakarta_Sans({
  variable: "--font-jakarta",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: {
    default: "RawatBareng Klinik",
    template: "%s · RawatBareng Klinik",
  },
  description:
    "Dashboard klinik RawatBareng: pantau kepatuhan minum obat, tensi, gula darah, dan jadwal kontrol pasien kronis.",
  robots: { index: false, follow: false },
};

export const viewport: Viewport = {
  themeColor: "#7c5cfc",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="id" className={`${jakarta.variable} h-full`}>
      <body className="min-h-full">{children}</body>
    </html>
  );
}
