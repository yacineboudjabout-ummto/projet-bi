import type { Dictionary } from "@/locales/fr";

export interface DashboardState {
  vue: string | null;
  [key: string]: unknown;
}
export interface DashboardEngine {
  resize(): void;
  snapshot(): DashboardState;
  destroy(): void;
}
export const POLICE: string;
export function mountDashboard(options: {
  data: unknown;
  echarts: unknown;
  text: Dictionary["dash"];
  font: string;
  rtl: boolean;
  saved: DashboardState | null;
  onView(view: string, previous: string | null): void;
}): DashboardEngine;
