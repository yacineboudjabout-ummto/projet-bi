"use client";

import { AnimatePresence, motion } from "framer-motion";
import { Check, ChevronDown, Languages } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/lib/i18n";
import { LANGS } from "@/lib/langs";
import { EASE } from "./motion";
import s from "./site.module.css";

export function LanguageSwitcher() {
  const { lang, setLang, t } = useI18n();
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const current = LANGS.find((l) => l.code === lang)!;

  useEffect(() => {
    if (!open) return;
    root.current?.querySelector<HTMLElement>("[aria-checked=true]")?.focus();
    const outside = (e: PointerEvent) => { if (!root.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, [open]);

  function onKeyDown(e: React.KeyboardEvent) {
    if (e.key === "Escape" && open) {
      setOpen(false);
      trigger.current?.focus();
    }
    if (e.key === "Tab") setOpen(false);
    if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
    e.preventDefault();
    if (!open) return setOpen(true);
    const items = [...root.current!.querySelectorAll<HTMLElement>("[role=menuitemradio]")];
    const step = e.key === "ArrowDown" ? 1 : -1;
    items[(items.indexOf(document.activeElement as HTMLElement) + step + items.length) % items.length].focus();
  }

  return (
    <div className={s.lang} ref={root} onKeyDown={onKeyDown}>
      <button ref={trigger} type="button" className={s.langButton} aria-haspopup="menu" aria-expanded={open} aria-label={`${t.common.language} : ${current.name}`} onClick={() => setOpen(!open)}>
        <Languages size={18} aria-hidden />
        <span>{current.short}</span>
        <ChevronDown size={16} aria-hidden className={s.chevron} />
      </button>
      <AnimatePresence>
        {open && (
          <motion.ul
            role="menu"
            aria-label={t.common.language}
            className={s.langMenu}
            initial={{ opacity: 0, y: -6 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -6 }}
            transition={{ duration: 0.16, ease: EASE }}
          >
            {LANGS.map((l) => (
              <li key={l.code} role="none">
                <button
                  type="button"
                  role="menuitemradio"
                  aria-checked={l.code === lang}
                  tabIndex={-1}
                  lang={l.code}
                  onClick={() => {
                    setOpen(false);
                    trigger.current?.focus();
                    if (l.code !== lang) setLang(l.code);
                  }}
                >
                  <span>{l.name}</span>
                  {l.code === lang && <Check size={16} aria-hidden />}
                </button>
              </li>
            ))}
          </motion.ul>
        )}
      </AnimatePresence>
    </div>
  );
}
