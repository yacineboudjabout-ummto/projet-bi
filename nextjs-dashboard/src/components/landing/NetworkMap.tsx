"use client";

import { AnimatePresence, motion } from "framer-motion";
import { useState } from "react";
import { EASE } from "@/components/motion";
import type { Facts } from "@/lib/facts";
import { useI18n } from "@/lib/i18n";
import s from "./landing.module.css";

type Line = Facts["lines"][number];
type Point = [number, number];

/* Schematic layout. In the data, the 12 lines follow 4 routes, three lines each:
   North-Centre-South, South-University-East, East-Station-West and West-Hospital-North. */
const N: Point = [380, 60], S: Point = [380, 560], W: Point = [120, 310], E: Point = [640, 310];
const GAP = 10;
/** Shift of a 45 degree corner that keeps parallel lines evenly spaced. */
const K = Math.tan(Math.PI / 8);

const ROUTES: Record<string, { points: (o: number) => Point[]; badge: Point }> = {
  "Terminus Nord": { points: (o) => [[N[0] + o, N[1]], [S[0] + o, S[1]]], badge: [412, 70] },
  "Terminus Sud": { points: (o) => [[S[0], S[1] + o], [470 + K * o, S[1] + o], [E[0] + o, 390 + K * o], [E[0] + o, E[1]]], badge: [260, 570] },
  "Terminus Est": { points: (o) => [[E[0], E[1] + o], [W[0], W[1] + o]], badge: [597, 252] },
  "Terminus Ouest": { points: (o) => [[W[0] + o, W[1]], [W[0] + o, 230 + K * o], [290 + K * o, N[1] + o], [N[0], N[1] + o]], badge: [77, 366] },
};

const STOPS: { name: string; at: Point; label: Point; anchor: "start" | "middle" | "end"; terminus?: boolean; angle?: number }[] = [
  { name: "Terminus Nord", at: N, label: [412, 54], anchor: "start", terminus: true },
  { name: "Terminus Sud", at: S, label: [346, 556], anchor: "end", terminus: true },
  { name: "Terminus Est", at: E, label: [640, 242], anchor: "middle", terminus: true },
  { name: "Terminus Ouest", at: W, label: [120, 357], anchor: "middle", terminus: true },
  { name: "Centre", at: [380, 185], label: [408, 191], anchor: "start" },
  { name: "Gare", at: [500, 310], label: [500, 350], anchor: "middle", angle: 90 },
  { name: "Université", at: [555, 475], label: [582, 499], anchor: "start", angle: 45 },
  { name: "Hôpital", at: [205, 145], label: [180, 130], anchor: "end", angle: 45 },
];

function toPath(points: Point[]) {
  const r = 26;
  return points.map(([x, y], i) => {
    if (i === 0) return `M${x} ${y}`;
    if (i === points.length - 1) return `L${x} ${y}`;
    const near = ([a, b]: Point): Point => {
      const d = Math.hypot(a - x, b - y);
      return [x + ((a - x) * r) / d, y + ((b - y) * r) / d];
    };
    const [ax, ay] = near(points[i - 1]), [bx, by] = near(points[i + 1]);
    return `L${ax} ${ay}Q${x} ${y} ${bx} ${by}`;
  }).join("");
}

const TONE: Record<string, string> = { Prioritaire: s.high, "À surveiller": s.watch, Satisfaisant: s.fine };

export function NetworkMap({ lines }: { lines: Line[] }) {
  const { t, pct, min, num, dir } = useI18n();
  const m = t.landing.map;
  const places = t.dash.places;
  const [chosen, setChosen] = useState<string | null>(null);
  const [hovered, setHovered] = useState<string | null>(null);
  const focus = hovered ?? chosen;
  const line = lines.find((l) => l.code === focus) ?? lines.find((l) => l.rank === 1)!;

  const drawn = lines.map((l) => {
    const route = ROUTES[l.stops[0]];
    const rank = lines.filter((x) => x.stops[0] === l.stops[0]).indexOf(l);
    return { ...l, path: toPath(route.points((rank - 1) * GAP)), badge: [route.badge[0] + rank * 30, route.badge[1]] as Point };
  });

  return (
    <figure className={s.map}>
      <svg viewBox="0 0 760 620" role="group" aria-label={m.label} direction="ltr" data-focus={focus ? "" : undefined} onPointerLeave={() => setHovered(null)}>
        {drawn.map((l, i) => (
          <g key={l.code} className={`${s.line} ${TONE[l.status]}`} data-on={l.code === line.code ? "" : undefined} onPointerEnter={() => setHovered(l.code)} onClick={() => setChosen(l.code)}>
            <path d={l.path} className={s.hit} />
            <motion.path d={l.path} className={s.track} initial={{ pathLength: 0 }} animate={{ pathLength: 1 }} transition={{ duration: 1.5, delay: 0.25 + i * 0.05, ease: EASE }} />
            {/* One bus per line; the longer the real line, the longer its trip. */}
            <circle r="4.5" className={s.bus}>
              <animateMotion dur={`${l.km * 1.3}s`} begin="2s" repeatCount="indefinite" calcMode="linear" keyPoints="0;1;0" keyTimes="0;0.5;1" path={l.path} />
            </circle>
          </g>
        ))}

        {STOPS.map((stop, i) => (
          <motion.g key={stop.name} className={s.stop} initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 0.7 + i * 0.07, duration: 0.4 }}>
            {stop.terminus
              ? <circle cx={stop.at[0]} cy={stop.at[1]} r="21" />
              : <rect x={stop.at[0] - 20} y={stop.at[1] - 8} width="40" height="16" rx="8" transform={`rotate(${stop.angle ?? 0} ${stop.at[0]} ${stop.at[1]})`} />}
            <text x={stop.label[0]} y={stop.label[1]} textAnchor={stop.anchor}>{places[stop.name] ?? stop.name}</text>
          </motion.g>
        ))}

        {drawn.map((l, i) => (
          <motion.g key={l.code} initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 1.1 + i * 0.04, duration: 0.3 }}>
            <g
              role="button"
              tabIndex={0}
              aria-pressed={l.code === line.code}
              aria-label={`${m.line} ${l.number}, ${t.common.classes[l.status]}`}
              className={`${s.badge} ${TONE[l.status]}`}
              onPointerEnter={() => setHovered(l.code)}
              onClick={() => setChosen(l.code)}
              onFocus={() => setHovered(l.code)}
              onBlur={() => setHovered(null)}
              onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); setChosen(l.code); } }}
            >
              <rect x={l.badge[0]} y={l.badge[1]} width="26" height="24" rx="5" />
              <text x={l.badge[0] + 13} y={l.badge[1] + 17.5} textAnchor="middle">{l.number}</text>
            </g>
          </motion.g>
        ))}
      </svg>

      <div className={s.picker} role="group" aria-label={m.help}>
        {lines.map((l) => (
          <button key={l.code} type="button" className={TONE[l.status]} aria-pressed={l.code === line.code} aria-label={`${m.line} ${l.number}, ${t.common.classes[l.status]}`} onClick={() => { setHovered(null); setChosen(l.code); }}>{l.number}</button>
        ))}
      </div>

      <figcaption className={s.detail} aria-live="polite">
        <AnimatePresence mode="wait" initial={false}>
          <motion.div key={line.code} className={s.detailIn} initial={{ opacity: 0, x: dir === "rtl" ? -10 : 10 }} animate={{ opacity: 1, x: 0 }} exit={{ opacity: 0 }} transition={{ duration: 0.16 }}>
            <p className={s.detailName}>
              <span className={`${s.chip} ${TONE[line.status]}`}>{line.number}</span>
              <span><b>{line.code}</b><br />{line.stops.map((x) => places[x] ?? x).join(" - ")}</span>
            </p>
            <dl>
              <div><dt>{m.occupancy}</dt><dd>{pct(line.occupancy)}</dd></div>
              <div><dt>{m.delay}</dt><dd>{min(line.delay)}</dd></div>
              <div><dt>{m.index}</dt><dd>{num(line.index, 2)}</dd></div>
            </dl>
          </motion.div>
        </AnimatePresence>
      </figcaption>
      <div className={s.legend}>
        <span>{m.legend}</span>
        <ul>
          {Object.entries(TONE).map(([status, tone]) => <li key={status} className={tone}><i />{t.common.classes[status]}</li>)}
        </ul>
        <span>{m.help}</span>
      </div>
    </figure>
  );
}
