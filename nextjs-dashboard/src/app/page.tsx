import { Landing } from "@/components/landing/Landing";
import { loadFacts } from "@/lib/facts";

export default async function Page() {
  return <Landing facts={await loadFacts()} />;
}
