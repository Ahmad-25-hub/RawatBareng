import type { Metadata } from "next";
import { OverviewPage } from "@/components/overview/overview-page";

export const metadata: Metadata = { title: "Beranda" };

export default function HomePage() {
  return <OverviewPage />;
}
