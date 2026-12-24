export const LANGS = [
  { code: "fr", name: "Français", short: "FR" },
  { code: "en", name: "English", short: "EN" },
  { code: "ar", name: "العربية", short: "AR" },
  { code: "kab", name: "Taqbaylit", short: "KAB" },
] as const;

export type Lang = (typeof LANGS)[number]["code"];

export const DEFAULT_LANG: Lang = "fr";
export const LANG_KEY = "bi04-lang";
/** Also written by the dashboard engine. */
export const THEME_KEY = "bi04-theme";

export const isLang = (v: unknown): v is Lang => LANGS.some((l) => l.code === v);
export const dirOf = (lang: Lang) => (lang === "ar" ? "rtl" : "ltr");

/**
 * Runs in <head> before the first paint. The page is prerendered in French, so for another saved language
 * the body stays hidden (see globals.css) until React has rendered the right one.
 */
export const BOOT_SCRIPT = `(function(){try{var d=document.documentElement,l=localStorage.getItem("${LANG_KEY}"),t=localStorage.getItem("${THEME_KEY}");if(t==="dark")d.dataset.theme=t;if(${JSON.stringify(LANGS.map((l) => l.code).filter((c) => c !== DEFAULT_LANG))}.indexOf(l)>-1){d.lang=l;d.dir=l==="ar"?"rtl":"ltr";d.dataset.boot=""}}catch(e){}})()`;
