"use client";

import Link from "next/link";
import { useI18n } from "@/lib/i18n";
import { LanguageSwitcher } from "./LanguageSwitcher";
import s from "./site.module.css";

export function Logo() {
  return (
    <svg viewBox="0 0 32 32" width="30" height="30" aria-hidden="true">
      <path d="M16 2v28" stroke="#67C7D4" strokeWidth="5" />
      <circle cx="16" cy="16" r="8" fill="#fff" />
    </svg>
  );
}

export function SiteHeader() {
  const { t } = useI18n();
  const nav = t.common.nav;
  return (
    <>
      <a className="evitement" href="#contenu">{t.common.skip}</a>
      <header className={s.header}>
        <div className={s.headerIn}>
          <Link href="/" className={s.brand}>
            <Logo />
            <span>{t.common.badge[0]}</span>
          </Link>
          <nav className={s.links}>
            <Link href="/#questions">{nav.questions}</Link>
            <Link href="/#architecture">{nav.architecture}</Link>
            <Link href="/#technologies">{nav.tech}</Link>
            <Link href="/exports">{nav.exports}</Link>
          </nav>
          <LanguageSwitcher />
          <Link href="/dashboard" className={s.headerCta}>{nav.dashboard}</Link>
        </div>
      </header>
    </>
  );
}
