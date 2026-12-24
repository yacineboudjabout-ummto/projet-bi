import type { Metadata } from "next";
import { DashboardView } from "@/dashboard/DashboardView";
import "./dashboard.css";

export const metadata: Metadata = { title: "Tableau de bord BI 04, réseau de transport urbain" };

export default function Page() {
  return <DashboardView />;
}
