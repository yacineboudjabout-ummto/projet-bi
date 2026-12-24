"use client";

import { animate, motion, stagger, useReducedMotion } from "framer-motion";
import { FileSpreadsheet, House } from "lucide-react";
import Link from "next/link";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { preload } from "react-dom";
import { LanguageSwitcher } from "@/components/LanguageSwitcher";
import { EASE } from "@/components/motion";
import { useI18n, useTitle } from "@/lib/i18n";
import { type DashboardState, mountDashboard, POLICE } from "./engine";
import { loadScript } from "./loadScript";

const ECHARTS = "/assets/echarts.min.js", DATA = "/data/dashboard_data.js";
const VIEWS = ["ensemble", "frequentation", "ponctualite", "priorites", "qualite"];

/* Markup of dashboard/index.html, plus a top bar. The engine fills the empty elements by id and owns the attributes it
   changes (hidden, aria-current, aria-pressed…): keep them constant here, and add no React children where it writes. */
export function DashboardView() {
  const { t, lang, dir } = useI18n();
  const calm = useReducedMotion();
  const p = t.dash.page;
  const [ready, setReady] = useState(false);
  const [stop, setStop] = useState<number | null>(null);
  const saved = useRef<DashboardState | null>(null);
  const release = useRef<(() => void) | null>(null);
  useTitle(t.dash.title);
  preload(ECHARTS, { as: "script" });
  preload(DATA, { as: "script" });

  useEffect(() => {
    let alive = true;
    loadScript(ECHARTS).then(() => loadScript(DATA)).then(() => { if (alive) setReady(true); }, console.error);
    return () => { alive = false; };
  }, []);

  /* A native "#view" link creates a history entry unknown to Next.js, which then ignores the Back button when it
     returns to it from another page. Giving the entry the router's own state fixes that. */
  useEffect(() => {
    const state = window.history.state;
    const adopt = () => { if (!window.history.state?.__NA) window.history.replaceState(state, "", window.location.href); };
    window.addEventListener("hashchange", adopt);
    return () => window.removeEventListener("hashchange", adopt);
  }, []);

  useEffect(() => {
    if (!ready) return;
    const { echarts, BI04_DATA } = window as unknown as { echarts: unknown; BI04_DATA: unknown };
    const main = document.getElementById("contenu")!;
    let entrance: ReturnType<typeof animate> | undefined;
    let frame = 0;

    const place = () => {
      const link = document.querySelector<HTMLElement>(".arret[aria-current]");
      if (link) setStop(link.offsetTop + link.offsetHeight / 2);
    };
    const engine = mountDashboard({
      data: BI04_DATA,
      echarts,
      text: t.dash,
      font: lang === "ar" || lang === "kab" ? getComputedStyle(document.body).fontFamily : POLICE,
      rtl: dir === "rtl",
      saved: saved.current,
      onView(view, previous) {
        place();
        if (view === previous || calm) return;
        entrance?.complete();
        const blocks = document.querySelectorAll(`#v-${view} :is(.entete, .filtres, .resume, .alerte, .carte, .titre-bloc)`);
        entrance = animate(blocks, { opacity: [0, 1], y: [18, 0] }, { duration: 0.45, ease: EASE, delay: stagger(0.045) });
      },
    });
    // Follows every width change: window, folded menu, scrollbar.
    const observer = new ResizeObserver(() => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => { engine.resize(); place(); });
    });
    observer.observe(main);

    release.current = () => {
      release.current = null;
      cancelAnimationFrame(frame);
      observer.disconnect();
      entrance?.complete();
      saved.current = engine.snapshot();
      engine.destroy();
    };
    return () => release.current?.();
  }, [ready, t, lang, dir, calm]);

  /* When the page is left, React removes its DOM before it runs the cleanup above, and a resize or hashchange event
     in between would reach an engine without a page. Layout cleanups run earlier, while the DOM is still there. */
  useLayoutEffect(() => () => release.current?.(), []);

  return (
    <div className="dash">
      <a className="evitement" href="#contenu">{t.common.skip}</a>
      <div className="app" id="app">
        <aside className="ligne" aria-label={p.navLabel}>
          <div className="ligne-tete">
            <strong>{p.network}</strong>
            <span>{p.project}</span>
          </div>
          <div className="plan">
          <nav>
            {VIEWS.map((v, i) => (
              <a key={v} className="arret" href={`#${v}`} title={p.nav[i]}><i></i><span>{p.nav[i]}</span></a>
            ))}
          </nav>
          {stop !== null && <motion.b className="bus" aria-hidden="true" initial={false} animate={{ y: stop }} transition={{ duration: calm ? 0 : 0.5, ease: EASE }} />}
          </div>
          <div className="ligne-pied">
            <button type="button" id="btn-theme" className="btn-lateral" aria-pressed="false">
              <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M10 2a8 8 0 1 0 0 16V2z" /><circle cx="10" cy="10" r="7.2" fill="none" stroke="currentColor" strokeWidth="1.6" /></svg>
              <span>{p.dark}</span>
            </button>
            <button type="button" id="btn-replier" className="btn-lateral" aria-expanded="true" title={p.fold}>
              <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M12.5 4 6.5 10l6 6" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>
              <span>{p.fold}</span>
            </button>
          </div>
        </aside>

        <div className="colonne">
          <header className="barre-haut">
            <Link href="/"><House size={18} aria-hidden /><span>{t.common.nav.home}</span></Link>
            <Link href="/exports"><FileSpreadsheet size={18} aria-hidden /><span>{t.common.nav.exports}</span></Link>
            <LanguageSwitcher />
          </header>

          <main id="contenu" tabIndex={-1}>
            {/* Vue d'ensemble */}
            <section className="vue" id="v-ensemble" aria-labelledby="t-ensemble">
              <header className="entete">
                <h1 id="t-ensemble">{p.h1}</h1>
                <p id="sous-ensemble"></p>
              </header>
              <div className="kpis" id="kpis"></div>
              <div className="grille g-2-1">
                <article className="carte" id="c-mois-mini"></article>
                <article className="carte">
                  <div className="carte-tete"><h2>{p.priorityLines}</h2><a className="lien" href="#priorites">{p.seeLines}</a></div>
                  <ol className="prioritaires" id="prioritaires"></ol>
                </article>
              </div>
              <article className="carte synthese">
                <h2>{p.takeaway}</h2>
                <ul id="synthese"></ul>
              </article>
            </section>

            {/* Fréquentation */}
            <section className="vue" id="v-frequentation" aria-labelledby="t-frequentation" hidden>
              <header className="entete">
                <h1 id="t-frequentation">{p.h2}</h1>
                <p>{p.p2}</p>
              </header>
              <div className="filtres">
                <div className="segment" id="f-jour" role="group" aria-label={p.dayType}>
                  <button type="button" data-v="tous">{p.dayAll}</button>
                  <button type="button" data-v="Ouvrable">{p.dayWork}</button>
                  <button type="button" data-v="Week-end">{p.dayWeekend}</button>
                </div>
                <label>{p.category} <select id="f-cat"></select></label>
                <label>{p.line} <select id="f-ligne"></select></label>
                <button type="button" className="btn" id="f-raz">{p.clear}</button>
              </div>
              <p className="resume" id="freq-resume" aria-live="polite"></p>
              <div className="grille g-1-1">
                <article className="carte" id="c-mois"></article>
                <article className="carte" id="c-juin"></article>
              </div>
              <article className="carte" id="c-charge"></article>
            </section>

            {/* Ponctualité */}
            <section className="vue" id="v-ponctualite" aria-labelledby="t-ponctualite" hidden>
              <header className="entete">
                <h1 id="t-ponctualite">{p.h3}</h1>
                <p>{p.p3}</p>
              </header>
              <div className="filtres">
                <span className="etiquette" id="lab-mesure">{p.measure}</span>
                <div className="segment" id="f-mesure" role="group" aria-labelledby="lab-mesure">
                  <button type="button" data-v="declare">{p.declared}</button>
                  <button type="button" data-v="hrhp">{p.clockGap}</button>
                </div>
              </div>
              <div className="alerte" id="mesure-note" aria-live="polite"></div>
              <div className="grille g-1-1">
                <article className="carte" id="c-tranche-min"></article>
                <article className="carte" id="c-tranche-pct"></article>
              </div>
              <div className="grille g-2-1 g-inverse">
                <article className="carte" id="c-retard-ligne"></article>
                <article className="carte" id="c-nuage"></article>
              </div>
            </section>

            {/* Priorités */}
            <section className="vue" id="v-priorites" aria-labelledby="t-priorites" hidden>
              <header className="entete">
                <h1 id="t-priorites">{p.h4}</h1>
                <p>{p.p4}</p>
              </header>
              <div className="vue">
                <article className="carte simulateur">
                  <div className="carte-tete"><h2>{p.weights}</h2><button type="button" className="btn" id="sim-raz">{p.reset}</button></div>
                  <div id="curseurs"></div>
                  <p className="note" id="sim-note" aria-live="polite"></p>
                </article>
                <article className="carte">
                  <div className="carte-tete">
                    <h2>{p.ranking}</h2>
                    <div className="outils">
                      <div className="segment petit" id="f-statut" role="group" aria-label={p.status}>
                        <button type="button" data-v="tous">{p.all}</button>
                        <button type="button" data-v="Prioritaire">{p.statusPriority}</button>
                        <button type="button" data-v="À surveiller">{p.statusWatch}</button>
                        <button type="button" data-v="Satisfaisant">{p.statusFine}</button>
                      </div>
                      <input type="search" id="q-ligne" placeholder={p.searchLine} aria-label={p.searchLine} />
                    </div>
                  </div>
                  <div className="defile"><table id="t-prio" className="tableau"></table></div>
                </article>
              </div>
              <h2 className="titre-bloc">{p.advice}</h2>
              <div className="recos" id="recos"></div>
            </section>

            {/* Qualité */}
            <section className="vue" id="v-qualite" aria-labelledby="t-qualite" hidden>
              <header className="entete">
                <h1 id="t-qualite">{p.h5}</h1>
                <p>{p.p5}</p>
              </header>
              <article className="carte">
                <div className="carte-tete"><h2>{p.path}</h2><span className="note" id="lot-info"></span></div>
                <div className="defile"><div className="parcours" id="parcours"></div></div>
              </article>
              <div className="grille g-1-1">
                <article className="carte">
                  <h2>{p.balance}</h2>
                  <div id="balance"></div>
                </article>
                <article className="carte">
                  <h2>{p.clash}</h2>
                  <div id="incoherence"></div>
                </article>
              </div>
              <article className="carte">
                <div className="carte-tete">
                  <h2>{p.anomalies}</h2>
                  <div className="outils">
                    <div className="segment petit" id="f-decision" role="group" aria-label={p.decision}>
                      <button type="button" data-v="tous">{p.decAll}</button>
                      <button type="button" data-v="REJETE">{p.decRejected}</button>
                      <button type="button" data-v="QUARANTAINE">{p.decQuarantine}</button>
                      <button type="button" data-v="CORRIGE">{p.decFixed}</button>
                    </div>
                    <input type="search" id="q-ano" placeholder={p.searchAnomalyHint} aria-label={p.searchAnomaly} />
                  </div>
                </div>
                <p className="note" id="ano-compte" aria-live="polite"></p>
                <div className="defile"><table id="t-ano" className="tableau"></table></div>
              </article>
              <article className="carte">
                <div className="carte-tete"><h2 id="ctl-titre">{p.controls}</h2></div>
                <div id="controles"></div>
              </article>
            </section>

            <footer className="pied">
              {p.foot.map((x) => <span key={x}>{x}</span>)}
            </footer>
          </main>
        </div>
      </div>
      <noscript><p className="noscript">{p.noscript}</p></noscript>
    </div>
  );
}
