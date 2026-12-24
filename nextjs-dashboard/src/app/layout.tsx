import type { Metadata } from "next";
import { Cairo, Noto_Sans } from "next/font/google";
import { Providers } from "@/components/Providers";
import { BOOT_SCRIPT } from "@/lib/langs";
import "./globals.css";

// Not preloaded: only Arabic and Kabyle use them. French and English keep Barlow, from public/assets.
const cairo = Cairo({ subsets: ["arabic"], variable: "--font-ar", preload: false });
const noto = Noto_Sans({ subsets: ["latin", "latin-ext"], axes: ["wdth"], variable: "--font-kab", preload: false });

export const metadata: Metadata = {
  title: "Présentation du projet BI 04, réseau de transport urbain",
  description:
    "Fréquentation, ponctualité et priorités du réseau de transport urbain, janvier à juin 2026. Projet BI 04, Groupe 4, UMMTO.",
  icons: {
    icon: "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Crect width='32' height='32' rx='7' fill='%231B365D'/%3E%3Cpath d='M16 5v22' stroke='%2367C7D4' stroke-width='4'/%3E%3Ccircle cx='16' cy='16' r='6' fill='%23fff'/%3E%3C/svg%3E",
  },
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    // lang, dir and data-theme are set before hydration by BOOT_SCRIPT, hence suppressHydrationWarning.
    <html lang="fr" dir="ltr" data-theme="light" data-scroll-behavior="smooth" className={`${cairo.variable} ${noto.variable}`} suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: BOOT_SCRIPT }} />
        {/* The original stylesheet, untouched. Additions live in globals.css, dashboard.css and the CSS modules. */}
        {/* eslint-disable-next-line @next/next/no-css-tags */}
        <link rel="stylesheet" href="/assets/style.css" />
        <noscript>
          <style>{`[style*="opacity:0"],[style*="translateY"]{opacity:1!important;transform:none!important}path{stroke-dasharray:none!important;stroke-dashoffset:0!important}i[style*="left:0%"]{display:none}`}</style>
        </noscript>
      </head>
      <body>
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
