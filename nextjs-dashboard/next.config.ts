import path from "node:path";
import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  images: { unoptimized: true },
  // Without this, the dev server refuses its scripts to http://127.0.0.1 and the page stays almost empty.
  allowedDevOrigins: ["127.0.0.1"],
  // The badge would sit on top of the sidebar buttons, which the original page does not have.
  devIndicators: false,
  // A lockfile also exists in a parent folder: keep Next.js scoped to this one.
  turbopack: { root: path.resolve(__dirname) },
};

export default nextConfig;
