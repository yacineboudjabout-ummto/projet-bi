import type { Metadata } from "next";
import { ExportsView } from "@/components/ExportsView";
import { loadExports } from "@/lib/facts";

export const metadata: Metadata = { title: "Exports et figures, projet BI 04" };

export default async function Page() {
  return <ExportsView {...await loadExports()} />;
}
