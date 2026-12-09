import type { Metadata } from "next";
import { ComingSoonPage } from "@/components/coming-soon";

export const metadata: Metadata = { title: "Jadwal kontrol" };

export default function Page() {
  return <ComingSoonPage page="kontrol" />;
}
