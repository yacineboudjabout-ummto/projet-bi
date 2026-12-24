"use client";

import { Download } from "lucide-react";
import type { Exports } from "@/lib/facts";
import { useI18n, useTitle } from "@/lib/i18n";
import s from "./exports.module.css";
import { Group, Item } from "./motion";
import { SiteFooter } from "./SiteFooter";
import { SiteHeader } from "./SiteHeader";
import { ZoomImage } from "./Zoom";

const SIZES: Record<string, [number, number]> = {
  fig01: [2176, 1549], fig02: [1982, 1385], fig03: [2234, 1385], fig04: [1982, 1330], fig05: [1982, 1385], fig06: [2307, 840], fig07: [2122, 1057],
};

export function ExportsView({ files, figures }: Exports) {
  const { t, num } = useI18n();
  const x = t.exports;
  useTitle(x.title);
  const groups = [
    { name: x.groups.views, files: files.filter((f) => f.name.startsWith("bi.")) },
    { name: x.groups.extracts, files: files.filter((f) => f.name.startsWith("dw_")) },
    { name: x.groups.controls, files: files.filter((f) => f.name.startsWith("controles")) },
  ];
  return (
    <div className="site">
      <SiteHeader />
      <main id="contenu" tabIndex={-1} className={s.main}>
        <Group className={s.head}>
          <Item><h1>{x.heading}</h1></Item>
          <Item as="p">{x.intro}</Item>
        </Group>
        {groups.map((g) => (
          <section key={g.name} className={s.section}>
            <h2>{g.name}</h2>
            <div className="defile">
              <table className={s.table}>
                <thead>
                  <tr><th>{x.content}</th><th>{x.file}</th><th className={s.n}>{x.rows}</th><th className={s.n}>{x.size}</th><th><span className={s.hidden}>{x.download}</span></th></tr>
                </thead>
                <tbody>
                  {g.files.map((f) => (
                    <tr key={f.name}>
                      <td>{x.files[f.name]}</td>
                      <td><bdi dir="ltr">{f.name}</bdi></td>
                      <td className={s.n}>{num(f.rows)}</td>
                      <td className={s.n}>{x.kb(num(f.bytes / 1024, 1))}</td>
                      <td className={s.n}>
                        <a href={`/exports/${f.name}`} download className={s.get} aria-label={`${x.download} ${f.name}`}><Download size={18} aria-hidden />{x.download}</a>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>
        ))}
        <section className={s.section}>
          <h2>{x.figures}</h2>
          <Group className={s.figures}>
            {figures.map((name) => {
              const [w, h] = SIZES[name.slice(0, 5)];
              return (
                <Item key={name}>
                  <ZoomImage src={`/figures/${name}`} alt={x.captions[name]} width={w} height={h} />
                  <p>{x.captions[name]}</p>
                </Item>
              );
            })}
          </Group>
        </section>
      </main>
      <SiteFooter />
    </div>
  );
}
