"use client";

import Link from "next/link";
import { useI18n } from "@/lib/i18n";
import { Logo } from "./SiteHeader";
import s from "./site.module.css";

export function SiteFooter() {
  const { t } = useI18n();
  const f = t.common.footer;
  return (
    <footer className={s.footer}>
      <div className={s.footerIn}>
        <div>
          <p className={s.footerBrand}><Logo />{f.project}</p>
          <p>{f.university}</p>
          <p>{f.department}</p>
          <p>{f.programme}</p>
        </div>
        <dl>
          <dt>{f.membersLabel}</dt>
          <dd dir="ltr">Ait Chaouche Lyes<br />Boudjabout Yacine<br />Harrouche Samy<br />Irnatene Nabil</dd>
          <dt>{f.teachersLabel}</dt>
          <dd dir="ltr">S. Lazib<br />R. Lachi</dd>
        </dl>
        <nav aria-label={f.explore}>
          <p>{f.explore}</p>
          <Link href="/">{t.common.nav.home}</Link>
          <Link href="/dashboard">{t.common.nav.dashboard}</Link>
          <Link href="/exports">{t.common.nav.exports}</Link>
        </nav>
      </div>
    </footer>
  );
}
