import type { Metadata } from "next";
import { ComingSoonPage } from "@/components/coming-soon";

export const metadata: Metadata = { title: "Pasien" };

export default function Page() {
  return <ComingSoonPage page="pasien" />;
}
