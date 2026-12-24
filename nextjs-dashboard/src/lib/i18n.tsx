"use client";

import { createContext, useContext, useEffect, useLayoutEffect, useMemo, useSyncExternalStore } from "react";
import { flushSync } from "react-dom";
import ar from "@/locales/ar";
import en from "@/locales/en";
import fr, { type Dictionary } from "@/locales/fr";
import kab from "@/locales/kab";
import { DEFAULT_LANG, dirOf, isLang, LANG_KEY, type Lang } from "./langs";

const DICTIONARIES: Record<Lang, Dictionary> = { fr, en, ar, kab };

/* ---- chosen language: localStorage, shared between tabs ---- */
const listeners = new Set<() => void>();
let fallback: Lang = DEFAULT_LANG; // used when storage is unavailable

function readLang(): Lang {
  try {
    const saved = localStorage.getItem(LANG_KEY);
    return isLang(saved) ? saved : DEFAULT_LANG;
  } catch {
    return fallback;
  }
}

function subscribe(notify: () => void) {
  listeners.add(notify);
  window.addEventListener("storage", notify);
  return () => {
    listeners.delete(notify);
    window.removeEventListener("storage", notify);
  };
}

function writeLang(lang: Lang) {
  fallback = lang;
  try {
    localStorage.setItem(LANG_KEY, lang);
  } catch {
    /* preference kept for this visit only */
  }
  const apply = () => flushSync(() => listeners.forEach((notify) => notify()));
  const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (document.startViewTransition && !calm) document.startViewTransition(apply);
  else apply();
}

/* ---- context ---- */
export interface I18n {
  lang: Lang;
  dir: "ltr" | "rtl";
  t: Dictionary;
  setLang(lang: Lang): void;
  num(value: number, digits?: number): string;
  pct(value: number, digits?: number): string;
  min(value: number, digits?: number): string;
}

const Context = createContext<I18n | null>(null);

export function I18nProvider({ children }: { children: React.ReactNode }) {
  const lang = useSyncExternalStore(subscribe, readLang, () => DEFAULT_LANG);

  useLayoutEffect(() => {
    // The first client render still uses French: wait for the saved language before revealing the page.
    if (lang !== readLang()) return;
    const html = document.documentElement;
    html.lang = lang;
    html.dir = dirOf(lang);
    delete html.dataset.boot;
  }, [lang]);

  const value = useMemo<I18n>(() => {
    const t = DICTIONARIES[lang];
    const num = (v: number, digits = 0) =>
      new Intl.NumberFormat(t.dash.locale, { minimumFractionDigits: digits, maximumFractionDigits: digits })
        .format(v)
        .replace(/\u202f/g, "\u00a0")
        .replace("-", t.dash.minus);
    return {
      lang,
      dir: dirOf(lang),
      t,
      setLang: writeLang,
      num,
      pct: (v, digits = 2) => num(v, digits) + t.dash.pct,
      min: (v, digits = 2) => num(v, digits) + t.dash.min,
    };
  }, [lang]);

  return <Context value={value}>{children}</Context>;
}

export function useI18n(): I18n {
  const value = useContext(Context);
  if (!value) throw new Error("useI18n must be used inside <I18nProvider>");
  return value;
}

/** Keeps the tab title in the chosen language; the prerendered title is French. */
export function useTitle(title: string) {
  useEffect(() => {
    const set = () => {
      if (document.title !== title) document.title = title;
    };
    set();
    // After a client navigation, Next.js commits the French <title> on its own schedule.
    const observer = new MutationObserver(set);
    observer.observe(document.head, { childList: true, subtree: true, characterData: true });
    return () => observer.disconnect();
  }, [title]);
}
