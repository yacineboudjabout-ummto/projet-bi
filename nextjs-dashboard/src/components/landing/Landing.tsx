"use client";

import { AnimatePresence, motion } from "framer-motion";
import { ArrowRight, Boxes, Check, ChartScatter, Database, FileSpreadsheet, Layers, TriangleAlert, Workflow } from "lucide-react";
import Link from "next/link";
import { useCallback, useRef, useState } from "react";
import { Counter, EASE, Group, Item, group, rise } from "@/components/motion";
import { SiteFooter } from "@/components/SiteFooter";
import { SiteHeader } from "@/components/SiteHeader";
import { ZoomImage } from "@/components/Zoom";
import type { Facts } from "@/lib/facts";
import { useI18n, useTitle } from "@/lib/i18n";
import { NetworkMap } from "./NetworkMap";
import s from "./landing.module.css";

export function Landing({ facts }: { facts: Facts }) {
  const { t } = useI18n();
  useTitle(t.landing.title);
  return (
    <div className="site">
      <SiteHeader />
      <main id="contenu" tabIndex={-1} className={s.main}>
        <Hero facts={facts} />
        <Highlights facts={facts} />
        <Overview facts={facts} />
        <Questions facts={facts} />
        <Architecture />
        <Tech />
      </main>
      <SiteFooter />
    </div>
  );
}

function Hero({ facts }: { facts: Facts }) {
  const { t, lang } = useI18n();
  const h = t.landing.hero;
  return (
    <section className={s.hero}>
      <div className={s.ambient} aria-hidden="true"><i /><i /><i /></div>
      <div className={s.heroIn}>
        <motion.div key={lang} variants={group} initial="hidden" animate="shown" className={s.heroText}>
          <motion.p variants={rise} className={s.badgeRow}>{t.common.badge.join(" · ")}</motion.p>
          <h1 aria-label={h.title}>
            {h.title.split(" ").map((word, i) => (
              <span key={i} aria-hidden="true" className={s.word}>
                <motion.span variants={{ hidden: { y: "110%" }, shown: { y: 0, transition: { duration: 0.7, ease: EASE } } }}>{word}</motion.span>{" "}
              </span>
            ))}
          </h1>
          <motion.p variants={rise} className={s.lead}>{h.lead}</motion.p>
          <motion.div variants={rise} className={s.actions}>
            <Link href="/dashboard" className={s.primary}>{t.common.openDashboard}<ArrowRight size={20} aria-hidden /></Link>
            <a href="#architecture" className={s.secondary}>{h.architecture}</a>
          </motion.div>
        </motion.div>
        <NetworkMap lines={facts.lines} />
      </div>
    </section>
  );
}

/* Same scales and target zones as the gauges of the dashboard. */
const GAUGES = [
  { key: "occupancy", max: 100, zone: [60, 85] },
  { key: "punctuality", max: 100, zone: [80, 100] },
  { key: "delay", max: 20, zone: [0, 5] },
  { key: "priority", max: 100, zone: [0, 40] },
] as const;

function Highlights({ facts }: { facts: Facts }) {
  const { t, num } = useI18n();
  const k = t.landing.kpi;
  const two = useCallback((v: number) => num(v, 2), [num]);
  const units = ["%", "%", t.dash.min.trim(), k.outOf];
  return (
    <section className={s.wrap} aria-label={k.heading}>
      <Group className={s.kpis}>
        {GAUGES.map((g, i) => {
          const { value, status } = facts.kpi[g.key];
          const good = status === "Conforme";
          return (
            <Item key={g.key} className={s.kpi}>
              <h2>{k[g.key]}</h2>
              <p className={s.kpiValue}><Counter value={value} format={two} /> <small>{units[i]}</small></p>
              <div className={s.gauge} dir="ltr" aria-hidden="true">
                <span style={{ left: `${(100 * g.zone[0]) / g.max}%`, width: `${(100 * (g.zone[1] - g.zone[0])) / g.max}%` }} />
                <motion.i initial={{ left: "0%" }} whileInView={{ left: `${(100 * value) / g.max}%` }} viewport={{ once: true }} transition={{ duration: 1.3, ease: EASE }} />
              </div>
              <p className={s.kpiFoot}>
                <span className={good ? s.good : s.bad}>{good ? <Check size={14} aria-hidden /> : <TriangleAlert size={14} aria-hidden />}{t.common.status[status]}</span>
                {k.target}{t.dash.colon}{k.targets[i]}
              </p>
            </Item>
          );
        })}
      </Group>
    </section>
  );
}

function Overview({ facts }: { facts: Facts }) {
  const { t, num } = useI18n();
  const o = t.landing.overview;
  const n = String(facts.correlation.n);
  const volumes = ["passengers", "trips", "lines", "vehicles", "stops", "controls"] as const;
  return (
    <section className={`${s.wrap} ${s.overview}`}>
      <Group>
        <Item as="h2">{o.heading}</Item>
        <Item as="p">{o.problem}</Item>
        <Item as="p" className={s.answer}>{o.answer(num(facts.correlation.r, 4), n, String(facts.contradictions))}</Item>
        <Item as="p" className={s.small}>{o.limits(n)}</Item>
      </Group>
      <div>
        <h3>{o.scope}</h3>
        <Group className={s.volumes}>
          {volumes.map((v) => (
            <Item key={v}>
              <b><Counter value={facts.volumes[v]} format={num} /></b>
              <span>{o.volumes[v]}</span>
            </Item>
          ))}
        </Group>
      </div>
    </section>
  );
}

const FIGURES = [
  { file: "fig01_frequentation_ligne_mois.png", w: 2176, h: 1549, view: "frequentation" },
  { file: "fig02_taux_charge_ligne.png", w: 1982, h: 1385, view: "frequentation" },
  { file: "fig03_retards_ligne_tranche.png", w: 2234, h: 1385, view: "ponctualite" },
  { file: "fig04_occupation_vs_retard.png", w: 1982, h: 1330, view: "ponctualite" },
  { file: "fig05_indice_priorite.png", w: 1982, h: 1385, view: "priorites" },
];

function Questions({ facts }: { facts: Facts }) {
  const { t, num, pct, min } = useI18n();
  const q = t.landing.questions;
  const [active, setActive] = useState(0);
  const [first, second] = facts.latest;
  const top = facts.lines.find((l) => l.rank === 1)!;
  const answers = [
    q.a1(pct(facts.juneDrop)),
    q.a2(facts.busiest.code, pct(facts.busiest.all), pct(facts.busiest.work), String(facts.overloaded)),
    q.a3(min(facts.eveningDelay), first.code, min(first.delay), second.code, min(second.delay)),
    q.a4(num(facts.correlation.r, 4), String(facts.correlation.n)),
    q.a5(facts.priorities.join(t.dash.comma), num(top.index, 2)),
  ];
  const figure = FIGURES[active];
  const caption = t.exports.captions[figure.file];
  return (
    <section id="questions" className={s.band}>
      <div className={s.wrap}>
        <Group className={s.head}>
          <Item as="h2">{q.heading}</Item>
          <Item as="p">{q.intro}</Item>
        </Group>
        <div className={s.questions}>
          <Group as="ol" className={s.route}>
            {q.items.map((item, i) => (
              <Item as="li" key={i}>
                <div data-on={i === active ? "" : undefined} className={s.station}>
                  <button type="button" aria-expanded={i === active} onClick={() => setActive(i)}>
                    <i>Q{i + 1}</i>
                    <span><b>{item.name}</b>{item.ask}</span>
                  </button>
                  <AnimatePresence initial={false}>
                    {i === active && (
                      <motion.div className={s.reply} initial={{ height: 0, opacity: 0 }} animate={{ height: "auto", opacity: 1 }} exit={{ height: 0, opacity: 0 }} transition={{ duration: 0.3, ease: EASE }}>
                        <p>{answers[i]}</p>
                        <Link href={`/dashboard#${FIGURES[i].view}`} className={s.more}>{q.see}<ArrowRight size={18} aria-hidden /></Link>
                      </motion.div>
                    )}
                  </AnimatePresence>
                </div>
              </Item>
            ))}
          </Group>
          <div className={s.figure}>
            <AnimatePresence mode="wait" initial={false}>
              <motion.div key={figure.file} initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }} transition={{ duration: 0.22, ease: EASE }}>
                <ZoomImage src={`/figures/${figure.file}`} alt={caption} width={figure.w} height={figure.h} eager />
                <p>{caption}</p>
              </motion.div>
            </AnimatePresence>
          </div>
        </div>
      </div>
    </section>
  );
}

const DIAGRAMS = [
  { file: "flux_bi.png", w: 3870, h: 570, icon: Workflow },
  { file: "mcd_oltp.png", w: 2617, h: 1723, icon: Boxes },
  { file: "mld_oltp.png", w: 2850, h: 1954, icon: Database },
  { file: "dw_constellation.png", w: 3005, h: 2185, icon: Layers },
];

function Architecture() {
  const { t, dir } = useI18n();
  const a = t.landing.architecture;
  const [active, setActive] = useState(0);
  const tabs = useRef<HTMLDivElement>(null);
  const tab = a.tabs[active];
  const diagram = DIAGRAMS[active];

  function onKeyDown(e: React.KeyboardEvent) {
    const forward = dir === "rtl" ? "ArrowLeft" : "ArrowRight", back = dir === "rtl" ? "ArrowRight" : "ArrowLeft";
    if (e.key !== forward && e.key !== back) return;
    e.preventDefault();
    const next = (active + (e.key === forward ? 1 : -1) + DIAGRAMS.length) % DIAGRAMS.length;
    setActive(next);
    tabs.current?.querySelectorAll("button")[next].focus();
  }

  return (
    <section id="architecture" className={s.wrap}>
      <Group className={s.head}>
        <Item as="h2">{a.heading}</Item>
        <Item as="p">{a.intro}</Item>
      </Group>
      <div role="tablist" aria-label={a.heading} className={s.tabs} ref={tabs} onKeyDown={onKeyDown}>
        {a.tabs.map((x, i) => {
          const Icon = DIAGRAMS[i].icon;
          return (
            <button key={i} type="button" role="tab" id={`tab-${i}`} aria-selected={i === active} aria-controls="diagram" tabIndex={i === active ? 0 : -1} onClick={() => setActive(i)}>
              {i === active && <motion.span layoutId="tab" className={s.tabMark} transition={{ duration: 0.32, ease: EASE }} />}
              <Icon size={19} aria-hidden /><span>{x.name}</span>
            </button>
          );
        })}
      </div>
      <Group>
        <Item>
          <div id="diagram" role="tabpanel" aria-labelledby={`tab-${active}`} className={s.panel} data-wide={active === 0 ? "" : undefined}>
            <AnimatePresence mode="wait" initial={false}>
              <motion.div key={active} className={s.panelIn} initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }} transition={{ duration: 0.24, ease: EASE }}>
                <ZoomImage src={`/models/${diagram.file}`} alt={tab.title} width={diagram.w} height={diagram.h} eager />
                <div>
                  <h3>{tab.title}</h3>
                  <p>{tab.text}</p>
                  <ul>{tab.facts.map((f) => <li key={f}><Check size={18} aria-hidden />{f}</li>)}</ul>
                </div>
              </motion.div>
            </AnimatePresence>
          </div>
        </Item>
      </Group>
    </section>
  );
}

const TECH_ICONS = [Database, Workflow, Boxes, ChartScatter, FileSpreadsheet, Layers];

function Tech() {
  const { t } = useI18n();
  const x = t.landing.tech;
  return (
    <section id="technologies" className={s.band}>
      <div className={s.wrap}>
        <h2 className={s.techTitle}>{x.heading}</h2>
        <Group as="ul" className={s.tech}>
          {x.names.map((name, i) => {
            const Icon = TECH_ICONS[i];
            return (
              <Item as="li" key={name}>
                <i><Icon size={22} aria-hidden /></i>
                <span><b>{name}</b>{x.items[i]}</span>
              </Item>
            );
          })}
        </Group>
      </div>
    </section>
  );
}
