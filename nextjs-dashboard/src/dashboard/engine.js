/* Moteur du tableau de bord BI 04, dérivé de dashboard/assets/app.js.
   Calculs, options ECharts et DOM identiques à l'original ; seuls changent :
   - les textes, lus dans le dictionnaire `T` de la langue active ;
   - le cycle de vie : mount() rend { destroy, snapshot, resize }, car la page peut être quittée puis rouverte. */
/* Police des graphiques de l'original, gardée pour le français et l'anglais. */
export const POLICE = 'Barlow, "Segoe UI", sans-serif';

export function mountDashboard({ data: D, echarts, text: T, font, rtl, saved, onView }) {
  const V = D.vues;
  const fin = new AbortController(), vie = { signal: fin.signal };
  const $ = s => document.querySelector(s), $$ = s => Array.from(document.querySelectorAll(s));
  const MOIS = T.months;
  const POIDS_REF = [30, 20, 30, 20];
  const calme = matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* ------------------------------------------------------------ outils */
  const nf = {};
  const nb = (v, d = 0) => v == null || isNaN(v) ? '–' : (nf[d] || (nf[d] = new Intl.NumberFormat(T.locale, { minimumFractionDigits: d, maximumFractionDigits: d }))).format(v).replace(/\u202f/g, '\u00a0').replace('-', T.minus);
  const pct = (v, d = 2) => nb(v, d) + T.pct;
  const min = (v, d = 2) => nb(v, d) + T.min;
  const signe = (v, d = 2) => (v > 0 ? T.plus : '') + pct(v, d);
  const esc = s => String(s == null ? '' : s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const insec = h => h.replace(/\b(?:LIG|TRJ|PON|KPI)-\d+\b|\b\d{4}-\d{2}-\d{2}\b/g, '<span class="nb">$&</span>');   // codes jamais coupés en fin de ligne
  const plat = s => String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const date = s => s.slice(8, 10) + '/' + s.slice(5, 7) + '/' + s.slice(0, 4);
  const somme = (t, f) => t.reduce((a, x) => a + f(x), 0);
  const moyenne = t => somme(t, x => x) / t.length;
  const quantile = (t, q) => { const s = [...t].sort((a, b) => a - b), k = (s.length - 1) * q, i = Math.floor(k); return s[i] + (k - i) * ((s[i + 1] ?? s[i]) - s[i]); };
  const arrondi = v => Math.round((v + Number.EPSILON) * 100) / 100;
  const css = n => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  const lire = k => { try { return localStorage.getItem(k); } catch { return null; } };
  const ecrire = (k, v) => { try { localStorage.setItem(k, v); } catch { /* stockage indisponible : préférence non conservée */ } };

  const LIGNES = Object.fromEntries(D.lignes.map(l => [l.code, l]));
  const CATS = ['Structurante', 'Principale', 'Desserte'];
  const UNIV = D.lignes.filter(l => l.arret_controle === 'Université').map(l => l.code);
  const lieu = s => s.replace(/Terminus (?:Nord|Sud|Est|Ouest)|Centre|Gare|Hôpital|Université/g, m => T.places[m] || m);
  const plage = s => T.slots[s] || s;
  const trace = c => lieu(LIGNES[c].nom.replace(/^Ligne \d+ : /, ''));
  const pastille = c => `<span class="num-ligne cat-${CATS.indexOf(LIGNES[c].categorie) + 1}" title="${c}">${c.slice(-2)}</span>`;
  const ICONES = {
    ok: '<svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2 6.5 5 9.5 10 3" fill="none" stroke="currentColor" stroke-width="2"/></svg>',
    moyen: '<svg viewBox="0 0 12 12" aria-hidden="true"><path d="M6 1 11.5 11H.5z" fill="currentColor"/></svg>',
    ko: '<svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 2.5l7 7m0-7-7 7" stroke="currentColor" stroke-width="2"/></svg>',
    info: '<svg viewBox="0 0 12 12" aria-hidden="true"><circle cx="6" cy="6" r="4" fill="currentColor"/></svg>'
  };
  const TON = { 'Conforme': 'ok', 'Hors cible': 'ko', 'Prioritaire': 'ko', 'À surveiller': 'moyen', 'Satisfaisant': 'ok', 'VALIDE': 'ok', 'CORRIGE': 'info', 'QUARANTAINE': 'moyen', 'REJETE': 'ko', 'OK': 'ok', 'KO': 'ko' };
  const NOMS = T.names;
  const badge = s => `<span class="badge b-${TON[s]}">${ICONES[TON[s]]}${NOMS[s] || s}</span>`;
  const classe = i => i >= 60 ? 'Prioritaire' : i >= 40 ? 'À surveiller' : 'Satisfaisant';
  const couleurIndice = i => `var(--${TON[classe(i)]})`;

  function segment(sel, init, onChange) {
    const boutons = $$(sel + ' button');
    const poser = v => boutons.forEach(b => b.setAttribute('aria-pressed', b.dataset.v === v));
    boutons.forEach(b => b.addEventListener('click', () => { poser(b.dataset.v); onChange(b.dataset.v); }, vie));
    poser(init);
    return poser;
  }

  /* ------------------------------------------------------------ cartes graphiques */
  const cartes = {};
  function carte(id, spec) {
    const el = document.getElementById(id);
    el.innerHTML = `<div class="carte-tete"><h2></h2><div class="outils">${spec.extra || ''}
      <button type="button" class="btn-fin" data-a="table" aria-pressed="false">${T.table}</button>
      <button type="button" class="btn-fin" data-a="png" title="${T.savePng}">PNG</button></div></div>
      <p class="sous"></p><div class="graphe" role="img" style="height:${spec.hauteur || 300}px"></div><div class="donnees defile" hidden></div>`;
    const c = cartes[id] = { el, spec, g: null, vue: el.closest('.vue').id, table: false };
    el.querySelector('[data-a=table]').addEventListener('click', e => {
      c.table = !c.table;
      e.target.setAttribute('aria-pressed', c.table);
      el.querySelector('.graphe').hidden = c.table;
      el.querySelector('.donnees').hidden = !c.table;
      dessiner(id);
    }, vie);
    el.querySelector('[data-a=png]').addEventListener('click', () => {
      if (c.table) el.querySelector('[data-a=table]').click();
      const a = document.createElement('a');
      a.href = c.g.getDataURL({ type: 'png', pixelRatio: 2, backgroundColor: css('--surface') });
      a.download = spec.fichier + '.png';
      document.body.appendChild(a); a.click(); a.remove();
    }, vie);
    if (saved && saved.tables.includes(id)) {
      c.table = true;
      el.querySelector('[data-a=table]').setAttribute('aria-pressed', true);
      el.querySelector('.graphe').hidden = true; el.querySelector('.donnees').hidden = false;
    }
  }
  function dessiner(id) {
    const c = cartes[id];
    if (document.getElementById(c.vue).hidden) return;
    const r = c.spec.calcul();
    c.el.querySelector('h2').textContent = r.titre;
    c.el.querySelector('.sous').textContent = r.sous || '';
    c.el.querySelector('.graphe').setAttribute('aria-label', r.titre + '. ' + (r.sous || ''));
    if (c.table) {
      c.el.querySelector('.donnees').innerHTML = `<table class="tableau"><thead><tr>${r.table.cols.map((x, i) => `<th${i ? ' class="n"' : ''}>${esc(x)}</th>`).join('')}</tr></thead><tbody>${r.table.rows.map(l => `<tr>${l.map((x, i) => `<td${i ? ' class="n"' : ''}>${esc(x)}</td>`).join('')}</tr>`).join('')}</tbody></table>`;
      return;
    }
    if (!c.g) {
      c.g = echarts.init(c.el.querySelector('.graphe'), null, { renderer: 'canvas' });
      if (c.spec.clic) c.g.on('click', p => c.spec.clic(p));
    }
    c.g.resize();
    c.g.setOption(habiller(r.option), { replaceMerge: ['series'] });   // l'infobulle ouverte reste valide pendant le redessin
  }
  const redessiner = () => Object.keys(cartes).forEach(dessiner);

  function habiller(o) {
    const encre = css('--encre'), encre2 = css('--encre2'), grille = css('--grille');
    const axe = a => Object.assign({
      axisLine: { show: a.type === 'category', lineStyle: { color: css('--bord') } }, axisTick: { show: false },
      splitLine: { show: a.type !== 'category', lineStyle: { color: grille } },
      nameTextStyle: { color: encre2, fontSize: 14 }
    }, a, { axisLabel: Object.assign({ color: encre2, fontSize: 14 }, a.axisLabel) });
    return Object.assign({ animation: !calme, animationDuration: 350, animationDurationUpdate: 250 }, o, {
      textStyle: { fontFamily: font, color: encre },
      xAxis: axe(o.xAxis), yAxis: axe(o.yAxis),
      legend: o.legend ? Object.assign({ top: 0, left: 0, itemWidth: 14, itemHeight: 10, itemGap: 18, icon: 'roundRect', textStyle: { color: encre2, fontSize: 14 } }, o.legend) : undefined,
      tooltip: Object.assign({ confine: true, backgroundColor: css('--surface'), borderColor: css('--bord'), padding: [10, 13], textStyle: { color: encre, fontSize: 15, fontFamily: font }, extraCssText: 'box-shadow:0 4px 14px rgb(10 20 40/.18);border-radius:7px;font-variant-numeric:tabular-nums' + (rtl ? ';direction:rtl;text-align:right' : '') }, o.tooltip)
    });
  }
  const repere = (v, texte, couleur, pos) => ({ xAxis: v, label: { formatter: texte, position: pos || 'end', color: couleur, fontSize: 14, fontWeight: 600 }, lineStyle: { color: couleur, type: 'dashed', width: 1.5 } });

  /* ------------------------------------------------------------ fréquentation */
  const F = saved ? saved.F : { jour: 'tous', cat: 'toutes', ligne: 'toutes' };
  const dansCat = c => F.cat === 'toutes' || (F.cat === 'univ' ? UNIV.includes(c) : LIGNES[c].categorie === F.cat);
  const agreger = (garde) => {
    const t = D.mois.filter(garde);
    const a = { pax: somme(t, x => x.nb_passagers), cap: somme(t, x => x.capacite_realisee), real: somme(t, x => x.courses_realisees), ann: somme(t, x => x.courses_annulees), c85: somme(t, x => x.courses_charge_85) };
    a.taux = 100 * a.pax / a.cap; a.p85 = 100 * a.c85 / a.real;
    return a;
  };
  const jourOk = x => F.jour === 'tous' || x.type_jour === F.jour;
  const NOMJOUR = T.days;
  const perimetre = () => (F.ligne !== 'toutes' ? F.ligne : T.scope[F.cat]) + T.comma + NOMJOUR[F.jour];

  function courbeMois(garde, titre, sous) {
    const m = MOIS.map((_, i) => agreger(x => x.num_mois === i + 1 && garde(x)));
    const vari = m.map((x, i) => i ? 100 * (x.pax / m[i - 1].pax - 1) : null);
    const c = css('--s1');
    return {
      titre, sous,
      option: {
        grid: { left: 8, right: 26, top: 34, bottom: 4, containLabel: true },
        xAxis: { type: 'category', data: MOIS, boundaryGap: false, axisLabel: { fontSize: 15 } },
        yAxis: { type: 'value', min: 0, splitNumber: 4, axisLabel: { formatter: v => nb(v) } },
        tooltip: { trigger: 'axis', formatter: p => { const i = p[0].dataIndex; return `<b>${MOIS[i]} 2026</b><br>${T.passengers(nb(m[i].pax))}<br>${T.tripsRun(nb(m[i].real))}<br>${T.occupancy}${T.colon}${pct(m[i].taux)}` + (i ? `<br>${T.vsPrevious}${T.colon}${signe(vari[i])}` : ''); } },
        series: [{
          type: 'line', data: m.map((x, i) => ({
            value: x.pax, symbolSize: i === 5 ? 13 : 8, itemStyle: i === 5 ? { color: css('--ko') } : {},
            label: { show: i === 5, formatter: signe(vari[5]), position: vari[5] < 0 ? 'bottom' : 'top', align: 'right', distance: 10, color: css('--ko'), fontWeight: 600, fontSize: 17 }
          })), lineStyle: { width: 3, color: c }, itemStyle: { color: c }, symbol: 'circle', areaStyle: { color: c, opacity: .08 }, emphasis: { scale: 1.3 }
        }]
      },
      table: { cols: T.monthly.cols, rows: m.map((x, i) => [MOIS[i], nb(x.pax), i ? signe(vari[i]) : '–', nb(x.real), pct(x.taux)]) }
    };
  }

  carte('c-mois-mini', { fichier: 'BI04_frequentation_mensuelle', hauteur: 268, calcul: () => courbeMois(() => true, T.monthly.title, T.monthly.mini) });
  carte('c-mois', { fichier: 'BI04_Q1_frequentation', hauteur: 330, calcul: () => courbeMois(x => jourOk(x) && (F.ligne !== 'toutes' ? x.code_ligne === F.ligne : dansCat(x.code_ligne)), T.monthly.title, T.monthly.scope(perimetre())) });
  carte('c-juin', {
    fichier: 'BI04_Q1_variation_juin', hauteur: 330,
    clic: p => choisirLigne(p.name),
    calcul: () => {
      const l = D.lignes.filter(x => dansCat(x.code)).map(x => {
        const a = agreger(y => y.code_ligne === x.code && y.num_mois === 5 && jourOk(y)), b = agreger(y => y.code_ligne === x.code && y.num_mois === 6 && jourOk(y));
        return { code: x.code, mai: a.pax, juin: b.pax, v: 100 * (b.pax / a.pax - 1) };
      }).sort((a, b) => b.v - a.v);
      const serie = (nom, garde, coul) => ({ name: nom, type: 'bar', stack: 'a', barWidth: '62%', itemStyle: { color: coul }, data: l.map(x => garde(x) ? { value: arrondi(x.v), itemStyle: { opacity: F.ligne === 'toutes' || F.ligne === x.code ? 1 : .35, borderRadius: x.v < 0 ? [4, 0, 0, 4] : [0, 4, 4, 0] }, label: { position: x.v < 0 ? 'left' : 'right' } } : '-'), label: { show: true, formatter: p => signe(p.value, 1), color: css('--encre'), fontSize: 14 } });
      const vals = l.map(x => x.v), lo = Math.min(0, ...vals), hi = Math.max(0, ...vals), marge = (hi - lo) * .2;
      return {
        titre: T.june.title, sous: (u => u.length ? T.june.range(pct(Math.max(...u)), pct(Math.min(...u))) : T.june.none)(l.filter(x => UNIV.includes(x.code)).map(x => x.v)) + T.june.hint,
        option: {
          grid: { left: 4, right: 12, top: 30, bottom: 0, containLabel: true }, legend: {},
          xAxis: { type: 'value', min: Math.floor(lo - marge), max: hi > 0 ? Math.ceil(hi + marge) : 0, axisLabel: { show: false }, splitLine: { show: false } },
          yAxis: { type: 'category', data: l.map(x => x.code), position: 'left', axisLabel: { fontSize: 14 }, axisLine: { onZero: false, show: false } },
          tooltip: { trigger: 'item', formatter: p => { const x = l[p.dataIndex]; return `<b>${x.code}</b> ${esc(trace(x.code))}<br>${T.june.may}${T.colon}${T.passengers(nb(x.mai))}<br>${T.june.june}${T.colon}${T.passengers(nb(x.juin))}<br>${T.june.change}${T.colon}${signe(x.v)}`; } },
          series: [serie(T.june.univ, x => UNIV.includes(x.code), css('--ko')), serie(T.june.other, x => !UNIV.includes(x.code), css('--s3'))]
        },
        table: { cols: T.june.cols, rows: [...l].reverse().map(x => [x.code, nb(x.mai), nb(x.juin), signe(x.v)]) }
      };
    }
  });
  carte('c-charge', {
    fichier: 'BI04_Q2_taux_occupation', hauteur: 420,
    clic: p => choisirLigne(p.name),
    calcul: () => {
      const l = D.lignes.filter(x => dansCat(x.code)).map(x => Object.assign({ code: x.code }, agreger(y => y.code_ligne === x.code && jourOk(y)))).sort((a, b) => a.taux - b.taux);
      const serie = (nom, garde, coul) => ({ name: nom, type: 'bar', stack: 'a', barMaxWidth: 24, itemStyle: { color: coul, borderRadius: [0, 4, 4, 0] }, label: { show: true, position: 'insideLeft', formatter: p => pct(p.value), color: css('--sur-barre'), fontSize: 14, fontWeight: 600 }, data: l.map(x => garde(x.taux) ? { value: arrondi(x.taux), itemStyle: { opacity: F.ligne === 'toutes' || F.ligne === x.code ? 1 : .35 } } : '-') });
      const s = [serie(T.load.low, t => t < 60, css('--moyen')), serie(T.load.ok, t => t >= 60 && t <= 85, css('--s2')), serie(T.load.high, t => t > 85, css('--ko'))];
      s[0].markLine = { silent: true, symbol: 'none', animation: false, data: [repere(60, '60' + T.pctLoose, css('--encre2')), repere(85, '85' + T.pctLoose, css('--encre2'))] };
      return {
        titre: T.load.title, sous: T.load.sub(NOMJOUR[F.jour]),
        option: {
          grid: { left: 4, right: 20, top: 52, bottom: 4, containLabel: true }, legend: {},
          xAxis: { type: 'value', min: 0, max: 110, interval: 20, axisLabel: { formatter: v => v > 100 ? '' : v + T.pctLoose } },
          yAxis: { type: 'category', data: l.map(x => x.code), axisLabel: { fontSize: 15 } },
          tooltip: { trigger: 'item', formatter: p => { const x = l[p.dataIndex]; return `<b>${x.code}</b> ${esc(trace(x.code))}<br>${T.lineOf[LIGNES[x.code].categorie]}<br>${T.occupancy}${T.colon}<b>${pct(x.taux)}</b><br>${T.load.seats(nb(x.pax), nb(x.cap))}<br>${T.load.trips(nb(x.real), nb(x.ann))}<br>${T.load.busy}${T.colon}${pct(x.p85)}`; } },
          series: s
        },
        table: { cols: T.load.cols, rows: [...l].reverse().map(x => [x.code, pct(x.taux), nb(x.pax), nb(x.cap), nb(x.real), nb(x.ann), pct(x.p85)]) }
      };
    }
  });

  function listeLignes() {
    $('#f-ligne').innerHTML = `<option value="toutes">${T.filter.allLines}</option>` + D.lignes.filter(l => dansCat(l.code)).map(l => `<option value="${l.code}">${l.code}, ${esc(trace(l.code))}</option>`).join('');
    $('#f-ligne').value = F.ligne;
  }
  function choisirLigne(c) { F.ligne = F.ligne === c ? 'toutes' : c; majFrequentation(); }
  function majFrequentation() {
    if (F.ligne !== 'toutes' && !dansCat(F.ligne)) F.ligne = 'toutes';
    $('#f-cat').value = F.cat; listeLignes();
    const a = agreger(x => jourOk(x) && (F.ligne !== 'toutes' ? x.code_ligne === F.ligne : dansCat(x.code_ligne)));
    $('#freq-resume').innerHTML = T.filter.summary(nb(a.pax), nb(a.real), pct(a.taux), esc(perimetre())) + (F.jour === 'tous' ? T.filter.holidays : '');
    ['c-mois', 'c-juin', 'c-charge'].forEach(dessiner);
  }
  $('#f-cat').innerHTML = `<option value="toutes">${T.filter.allCats}</option>` + CATS.map(c => `<option value="${c}">${T.cats[c]}</option>`).join('') + `<option value="univ">${T.filter.univ}</option>`;
  const poserJour = segment('#f-jour', F.jour, v => { F.jour = v; majFrequentation(); });
  $('#f-cat').addEventListener('change', e => { F.cat = e.target.value; majFrequentation(); }, vie);
  $('#f-ligne').addEventListener('change', e => { F.ligne = e.target.value; majFrequentation(); }, vie);
  $('#f-raz').addEventListener('click', () => { Object.assign(F, { jour: 'tous', cat: 'toutes', ligne: 'toutes' }); poserJour('tous'); majFrequentation(); }, vie);

  /* ------------------------------------------------------------ ponctualité */
  const P = saved ? saved.P : { mesure: 'declare', niveau: 'course' };
  const retard = r => P.mesure === 'declare' ? r.retard_declare_min : r.ecart_hr_hp_min;
  const nomMesure = () => P.mesure === 'declare' ? T.delay.declared : T.delay.gap;
  const stats = t => { const v = t.map(retard); return { n: v.length, moy: moyenne(v), med: quantile(v, .5), p90: quantile(v, .9), s5: 100 * v.filter(x => x > 5).length / v.length, s10: 100 * v.filter(x => x > 10).length / v.length }; };
  const parTranche = () => D.tranches.map(t => ({ t, r: D.releves.filter(r => r.code_tranche === t.code) })).filter(x => x.r.length).map(x => Object.assign({ nom: plage(x.t.libelle) }, stats(x.r)));
  const etiqTranche = n => n.replace(' (', '\n').replace(')', '');
  const barres = (nom, data, coul, f) => ({ name: nom, type: 'bar', barMaxWidth: 34, barGap: '8%', itemStyle: { color: coul, borderRadius: [4, 4, 0, 0] }, label: { show: true, position: 'top', formatter: p => f(p.value), color: css('--encre'), fontSize: 13 }, data });
  const bulleTranche = s => p => { const x = s[p[0].dataIndex]; return `<b>${esc(x.nom)}</b><br>${T.readings(x.n)}<br>${T.mean}${T.colon}${min(x.moy)}<br>${T.median}${T.colon}${min(x.med)}<br>${T.p90}${T.colon}${min(x.p90)}<br>${T.over5}${T.colon}${pct(x.s5)}<br>${T.over10}${T.colon}${pct(x.s10)}`; };
  const tableTranche = s => ({ cols: T.delay.slotCols, rows: s.map(x => [x.nom, x.n, min(x.moy), min(x.med), min(x.p90), pct(x.s5), pct(x.s10)]) });

  carte('c-tranche-min', {
    fichier: 'BI04_Q3_retard_tranche', hauteur: 310, calcul: () => {
      const s = parTranche();
      return {
        titre: T.delay.bySlot(nomMesure()), sous: T.delay.bySlotSub,
        option: {
          grid: { left: 4, right: 8, top: 40, bottom: 0, containLabel: true }, legend: {},
          xAxis: { type: 'category', data: s.map(x => etiqTranche(x.nom)), axisLabel: { interval: 0, lineHeight: 18 } },
          yAxis: { type: 'value', min: 0, max: 20, interval: 5 }, tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, formatter: bulleTranche(s) },
          series: [barres(T.mean, s.map(x => arrondi(x.moy)), css('--s1'), v => nb(v, 1)), barres(T.median, s.map(x => arrondi(x.med)), css('--s2'), v => nb(v, 1)), barres(T.p90, s.map(x => arrondi(x.p90)), css('--s3'), v => nb(v, 1))]
        }, table: tableTranche(s)
      };
    }
  });
  carte('c-tranche-pct', {
    fichier: 'BI04_Q3_part_retards', hauteur: 310, calcul: () => {
      const s = parTranche();
      const b = barres(T.over5, s.map(x => arrondi(x.s5)), css('--s1'), v => nb(v, 0) + T.pctLoose);
      b.markLine = { silent: true, symbol: 'none', animation: false, data: [{ yAxis: 20, lineStyle: { color: css('--ok'), type: 'dashed', width: 2 }, label: { show: false } }] };
      b.z = 3;
      return {
        titre: T.delay.share, sous: T.delay.shareSub,
        option: {
          grid: { left: 4, right: 8, top: 40, bottom: 0, containLabel: true }, legend: {},
          xAxis: { type: 'category', data: s.map(x => etiqTranche(x.nom)), axisLabel: { interval: 0, lineHeight: 18 } },
          yAxis: { type: 'value', min: 0, max: 100, interval: 25, axisLabel: { formatter: '{value}' + T.pctLoose } }, tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, formatter: bulleTranche(s) },
          series: [b, barres(T.over10, s.map(x => arrondi(x.s10)), css('--s2'), v => nb(v, 0) + T.pctLoose)]
        }, table: tableTranche(s)
      };
    }
  });
  carte('c-retard-ligne', {
    fichier: 'BI04_Q3_retard_ligne', hauteur: 400, calcul: () => {
      const l = D.lignes.map(x => { const r = D.releves.filter(y => y.code_ligne === x.code); return Object.assign({ code: x.code, tranche: plage(D.tranches.find(t => t.code === r[0].code_tranche).libelle) }, stats(r)); }).sort((a, b) => a.moy - b.moy || b.code.localeCompare(a.code));
      return {
        titre: T.delay.byLine(nomMesure()), sous: T.delay.byLineSub,
        option: {
          grid: { left: 4, right: 16, top: 50, bottom: 0, containLabel: true }, legend: {},
          xAxis: { type: 'value', min: 0, max: 20, interval: 5 }, yAxis: { type: 'category', data: l.map(x => x.code) },
          tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, formatter: p => { const x = l[p[0].dataIndex]; return `<b>${x.code}</b> ${esc(trace(x.code))}<br>${T.delay.check}${T.colon}${esc(x.tranche)}<br>${T.readings(x.n)}<br>${T.mean}${T.colon}<b>${min(x.moy)}</b><br>${T.median}${T.colon}${min(x.med)}<br>${T.p90}${T.colon}${min(x.p90)}<br>${T.over5}${T.colon}${pct(x.s5)}`; } },
          series: [{ name: T.mean, type: 'bar', barWidth: '58%', itemStyle: { color: css('--s1'), borderRadius: [0, 4, 4, 0] }, label: { show: true, position: 'insideLeft', color: '#fff', formatter: p => nb(p.value, 2), fontWeight: 600, fontSize: 14 }, data: l.map(x => arrondi(x.moy)), markLine: { silent: true, symbol: 'none', animation: false, data: [repere(5, T.delay.five, css('--ok'))] } },
            { name: T.p90, type: 'scatter', symbolSize: 11, itemStyle: { color: css('--s2'), borderColor: css('--surface'), borderWidth: 2 }, data: l.map(x => arrondi(x.p90)) }]
        },
        table: { cols: T.delay.lineCols, rows: [...l].reverse().map(x => [x.code, x.tranche, x.n, min(x.moy), min(x.med), min(x.p90), pct(x.s5), pct(x.s10)]) }
      };
    }
  });

  function regression(pts) {
    const n = pts.length, mx = moyenne(pts.map(p => p.x)), my = moyenne(pts.map(p => p.y));
    const sxy = somme(pts, p => (p.x - mx) * (p.y - my)), sxx = somme(pts, p => (p.x - mx) ** 2), syy = somme(pts, p => (p.y - my) ** 2);
    return { n, r: syy < 1e-12 ? null : sxy / Math.sqrt(sxx * syy), a: sxy / sxx, b: my - sxy / sxx * mx };
  }
  const paires = () => P.niveau === 'course'
    ? D.releves.map(r => ({ x: 100 * r.nb_passagers / r.capacite, y: retard(r), r }))
    : D.lignes.map(l => { const a = agreger(y => y.code_ligne === l.code), s = stats(D.releves.filter(r => r.code_ligne === l.code)); return { x: a.taux, y: s.moy, l: l.code, n: s.n }; });
  carte('c-nuage', {
    fichier: 'BI04_Q4_occupation_retard', hauteur: 400,
    extra: `<div class="segment petit" id="f-niveau" role="group" aria-label="${T.cloud.level}"><button type="button" data-v="course">${T.cloud.byTrip}</button><button type="button" data-v="ligne">${T.cloud.byLine}</button></div>`,
    calcul: () => {
      const pts = paires(), g = regression(pts), xs = pts.map(p => p.x), x0 = Math.min(...xs), x1 = Math.max(...xs), crs = P.niveau === 'course';
      const sous = g.r == null ? T.cloud.flat(g.n)
        : T.cloud.sub(g.n, nb(g.r, 4));
      const serie = (nom, garde, coul, forme, taille) => ({ name: nom, type: 'scatter', symbol: forme, symbolSize: taille, itemStyle: { color: coul, opacity: .82, borderColor: css('--surface'), borderWidth: 1.5 }, data: pts.filter(garde).map(p => ({ value: [p.x, p.y], p })), emphasis: { scale: 1.4 } });
      const s = crs ? [serie(T.cloud.clash, p => p.r.flag_incoherence, css('--s1'), 'circle', 12), serie(T.cloud.fine, p => !p.r.flag_incoherence, css('--moyen'), 'diamond', 17)]
        : [Object.assign(serie(T.cloud.line, () => true, css('--s1'), 'circle', 15), { label: { show: true, position: 'top', formatter: p => p.data.p.l.slice(-2), color: css('--encre'), fontWeight: 600, fontSize: 14 } })];
      s.push({ name: T.cloud.trend, type: 'line', symbol: 'none', silent: true, lineStyle: { color: css('--encre2'), type: 'dashed', width: 2 }, itemStyle: { color: css('--encre2') }, tooltip: { show: false }, data: [[x0, g.a * x0 + g.b], [x1, g.a * x1 + g.b]] });
      return {
        titre: T.cloud.title, sous,
        option: {
          grid: { left: 26, right: 18, top: 38, bottom: 26, containLabel: true }, legend: {},
          xAxis: { type: 'value', name: T.cloud.x, nameLocation: 'middle', nameGap: 28, min: crs ? 0 : 50, max: crs ? 120 : 90, interval: crs ? 20 : 10 },
          yAxis: { type: 'value', name: T.cloud.y(nomMesure()), nameLocation: 'middle', nameGap: 32, min: 0, max: 20, interval: 5 },
          tooltip: { trigger: 'item', formatter: q => { const p = q.data.p; if (!p) return ''; return crs ? `<b>${esc(p.r.ref_releve)}</b>, ${p.r.code_ligne}, ${p.r.code_trajet}<br>${T.cloud.when(date(p.r.date_releve), p.r.heure_prevue, esc(lieu(p.r.nom_arret)))}<br>${T.occupancy}${T.colon}${pct(p.x)} ${T.cloud.of(nb(p.r.nb_passagers), nb(p.r.capacite))}<br>${T.delay.declared}${T.colon}${nb(p.r.retard_declare_min)}${T.minLoose}<br>${T.delay.gap}${T.colon}${nb(p.r.ecart_hr_hp_min)}${T.minLoose}<br>${p.r.flag_incoherence ? T.cloud.disagree : T.cloud.agree}` : `<b>${p.l}</b> ${esc(trace(p.l))}<br>${T.occupancy}${T.colon}${pct(p.x)}<br>${T.cloud.meanOf(nomMesure())}${T.colon}${min(p.y)}<br>${T.readings(p.n)}`; } },
          series: s
        },
        table: crs ? { cols: T.cloud.tripCols, rows: pts.map(p => [p.r.ref_releve, p.r.code_ligne, date(p.r.date_releve), pct(p.x), nb(p.r.retard_declare_min) + T.minLoose, nb(p.r.ecart_hr_hp_min) + T.minLoose, p.r.flag_incoherence ? T.cloud.no : T.cloud.yes]) }
          : { cols: T.cloud.lineCols(nomMesure()), rows: pts.map(p => [p.l, pct(p.x), min(p.y), p.n]) }
      };
    }
  });
  segment('#f-niveau', P.niveau, v => { P.niveau = v; dessiner('c-nuage'); });
  function majPonctualite() {
    const s = stats(D.releves), n = $('#mesure-note');
    n.classList.toggle('neutre', P.mesure === 'declare');
    n.innerHTML = P.mesure === 'declare'
      ? T.delay.noteDeclared(min(s.moy), min(s.med), min(s.p90), pct(100 - s.s5))
      : T.delay.noteGap(s.n);
    ['c-tranche-min', 'c-tranche-pct', 'c-retard-ligne', 'c-nuage'].forEach(dessiner);
  }
  segment('#f-mesure', P.mesure, v => { P.mesure = v; majPonctualite(); });

  /* ------------------------------------------------------------ priorités */
  const CRITERES = [
    { k: 'taux', nom: T.rank.criteria[0] }, { k: 'p85', nom: T.rank.criteria[1] },
    { k: 's5', nom: T.rank.criteria[2] }, { k: 'moy', nom: T.rank.criteria[3] }];
  const base = D.lignes.map(l => {
    const a = agreger(x => x.code_ligne === l.code), r = D.releves.filter(x => x.code_ligne === l.code), v = r.map(x => x.retard_declare_min), h = r.map(x => x.ecart_hr_hp_min);
    return { code: l.code, taux: a.taux, p85: a.p85, n: r.length, s5: 100 * v.filter(x => x > 5).length / v.length, moy: moyenne(v), h5: 100 * h.filter(x => x > 5).length / h.length, hm: moyenne(h) };
  });
  const norme = k => { const v = base.map(x => x[k]), a = Math.min(...v), b = Math.max(...v); return x => b - a < 1e-12 ? 0 : (x[k] - a) / (b - a); };
  const N = Object.fromEntries(['taux', 'p85', 's5', 'moy', 'h5', 'hm'].map(k => [k, norme(k)]));
  const indice = (x, w, k) => arrondi(100 * somme(k, (c) => w[k.indexOf(c)] * N[c](x)));
  let poids = saved ? saved.poids : [...POIDS_REF];
  const S = saved ? saved.S : { tri: 'rang', sens: 1, statut: 'tous', q: '' };
  const parts = () => { const t = somme(poids, x => x); return t ? poids.map(x => x / t) : null; };
  function scores(w) {
    const l = base.map(x => Object.assign({}, x, { indice: indice(x, w, ['taux', 'p85', 's5', 'moy']), hrhp: indice(x, w, ['taux', 'p85', 'h5', 'hm']) }));
    l.forEach(x => { x.rang = 1 + l.filter(y => y.indice > x.indice).length; x.statut = classe(x.indice); });
    return l;
  }
  const REF = Object.fromEntries(scores(POIDS_REF.map(x => x / 100)).map(x => [x.code, x]));
  $('#curseurs').innerHTML = CRITERES.map((c, i) => `<div class="curseur-l"><label for="w${i}">${c.nom}</label><output id="o${i}" for="w${i}"></output><input type="range" id="w${i}" min="0" max="100" step="5" value="${poids[i]}"></div>`).join('');
  const COLS = [['rang', 'n'], ['code', ''], ['indice', ''], ['statut', ''], ['taux', 'n'], ['p85', 'n'], ['s5', 'n'], ['moy', 'n'], ['n', 'n'], ['hrhp', 'n']].map(([k, c], i) => [k, T.rank.cols[i], c]);
  $('#t-prio').innerHTML = `<thead><tr>${COLS.map(c => `<th class="${c[2]}" data-k="${c[0]}"><button type="button">${c[1]}</button></th>`).join('')}</tr></thead><tbody></tbody>`;
  $$('#t-prio th').forEach(th => th.firstChild.addEventListener('click', () => {
    const k = th.dataset.k;
    if (S.tri === k) S.sens = -S.sens; else { S.tri = k; S.sens = ['rang', 'code', 'statut'].includes(k) ? 1 : -1; }
    majPriorites();
  }, vie));
  function majPriorites() {
    const w = parts();
    CRITERES.forEach((c, i) => { $('#w' + i).value = poids[i]; $('#o' + i).textContent = w ? nb(100 * w[i], Number.isInteger(arrondi(100 * w[i])) ? 0 : 1) + T.pctLoose : '0' + T.pctLoose; $('#w' + i).setAttribute('aria-valuetext', $('#o' + i).textContent); });
    const defaut = w && w.every((x, i) => Math.abs(x - POIDS_REF[i] / 100) < 1e-9);
    const l = scores(w || POIDS_REF.map(x => x / 100));
    const nPrio = l.filter(x => x.statut === 'Prioritaire').length;
    $('#sim-note').textContent = !w ? T.rank.zero
      : (defaut ? T.rank.reference : T.rank.scaled) + T.rank.count(nPrio);
    const q = plat(S.q);
    const vis = l.filter(x => (S.statut === 'tous' || x.statut === S.statut) && plat([x.code, LIGNES[x.code].nom, LIGNES[x.code].categorie, trace(x.code), T.cats[LIGNES[x.code].categorie]].join(' ')).includes(q))
      .sort((a, b) => S.sens * (typeof a[S.tri] === 'string' ? a[S.tri].localeCompare(b[S.tri], 'fr') : a[S.tri] - b[S.tri]) || a.rang - b.rang);
    $$('#t-prio th').forEach(th => th.dataset.k === S.tri ? th.setAttribute('aria-sort', S.sens > 0 ? 'ascending' : 'descending') : th.removeAttribute('aria-sort'));
    $('#t-prio tbody').innerHTML = vis.map(x => {
      const d = REF[x.code].rang - x.rang;
      return `<tr><td class="n">${x.rang}${d ? `<span class="mouv" title="${T.rank.refRank}${T.colon}${REF[x.code].rang}">${d > 0 ? '▲' : '▼'}${Math.abs(d)}</span>` : ''}</td>
        <td><div class="lig-nom">${pastille(x.code)}<span>${x.code}</span></div></td>
        <td><div class="indice"><span>${nb(x.indice, 2)}</span><span class="barre"><i style="width:${x.indice}%;background:${couleurIndice(x.indice)}"></i></span></div></td>
        <td>${badge(x.statut)}</td><td class="n">${pct(x.taux)}</td><td class="n">${pct(x.p85)}</td><td class="n">${pct(x.s5)}</td><td class="n">${min(x.moy)}</td><td class="n">${x.n}</td><td class="n">${nb(x.hrhp, 2)}</td></tr>`;
    }).join('') || `<tr><td class="vide" colspan="${COLS.length}">${T.rank.empty}</td></tr>`;
  }
  CRITERES.forEach((c, i) => $('#w' + i).addEventListener('input', e => { poids[i] = +e.target.value; majPriorites(); }, vie));
  $('#sim-raz').addEventListener('click', () => { poids = [...POIDS_REF]; majPriorites(); }, vie);
  segment('#f-statut', S.statut, v => { S.statut = v; majPriorites(); });
  $('#q-ligne').addEventListener('input', e => { S.q = e.target.value; majPriorites(); }, vie);

  /* recommandations : chiffres calculés sur les données embarquées */
  const ouv = c => agreger(x => x.code_ligne === c && x.type_jour === 'Ouvrable').taux;
  const we = agreger(x => x.type_jour === 'Week-end').taux;
  const soir = D.releves.filter(r => r.code_tranche === 'TH05'), soirV = soir.map(r => r.retard_declare_min);
  const RECOS = [
    ['R1', T.advice.r1[0], T.advice.r1Text(pct(ouv('LIG-011')), pct(ouv('LIG-002')), pct(ouv('LIG-001'))), ['LIG-011', 'LIG-002', 'LIG-001'], T.advice.r1[1]],
    ['R2', T.advice.r2[0], T.advice.r2Text(pct(100 * soirV.filter(x => x > 5).length / soirV.length), min(moyenne(soirV))), ['LIG-011', 'LIG-012'], T.advice.r2[1]],
    ['R3', T.advice.r3[0], T.advice.r3Text(pct(we)), UNIV, T.advice.r3[1]],
    ['R4', T.advice.r4[0], T.advice.r4Text(V.vw_Anomalies_Detail.length), [], T.advice.r4[1]]];
  $('#recos').innerHTML = RECOS.map(r => `<article class="carte reco"><h3><span class="code">${r[0]}</span> ${r[1]}</h3>${r[3].length ? `<div class="lignes">${r[3].map(pastille).join('')}</div>` : ''}<p>${insec(r[2])}</p><p class="but"><span>${T.advice.goal}</span>${r[4]}</p></article>`).join('');

  /* ------------------------------------------------------------ vue d'ensemble */
  const K = Object.fromEntries(V.vw_KPI_Synthese.map(k => [k.code_kpi, k]));
  const tot = stats(D.releves), reseau = agreger(() => true);
  const kpi = (k, titre, unite, max, z, cible, note) => `<article class="carte kpi"><h2>${titre}</h2>
    <div class="kpi-val">${nb(K[k].valeur, 2)}<small>${unite}</small></div>
    <div><div class="jauge" role="img" aria-label="${T.kpi.aria(nb(K[k].valeur, 2), unite, cible)}"><span class="cible" style="left:${100 * z[0] / max}%;width:${100 * (z[1] - z[0]) / max}%"></span><span class="curseur" style="left:${100 * K[k].valeur / max}%"></span></div>
    <div class="jauge-ech"><span>0</span><span>${max}</span></div></div>
    <p class="kpi-cible">${badge(K[k].statut)}<span>${T.kpi.target}${T.colon}${cible}</span></p><p class="note">${note}</p></article>`;
  $('#kpis').innerHTML =
    kpi('KPI1', T.kpi.titles[0], T.kpi.units[0], 100, [60, 85], T.kpi.targets[0], T.kpi.n1(nb(reseau.real))) +
    kpi('KPI2', T.kpi.titles[1], T.kpi.units[0], 100, [80, 100], T.kpi.targets[1], T.kpi.n2(pct(100 - tot.s10))) +
    kpi('KPI3', T.kpi.titles[2], T.kpi.units[1], 20, [0, 5], T.kpi.targets[2], T.kpi.n3(nb(tot.med), nb(tot.p90))) +
    kpi('KPI4', T.kpi.titles[3], T.kpi.units[2], 100, [0, 40], T.kpi.targets[3], T.kpi.n4(V.vw_Q5_Priorite_Ajustement[0].code_ligne, V.vw_Q5_Priorite_Ajustement.filter(x => x.classe_priorite === 'Prioritaire').length));
  $('#sous-ensemble').textContent = T.kpi.sub(D.lignes.length, nb(reseau.pax), nb(reseau.real + reseau.ann));
  $('#prioritaires').innerHTML = [...V.vw_Q5_Priorite_Ajustement].sort((a, b) => a.rang_priorite - b.rang_priorite).slice(0, 4).map(x => `<li>${pastille(x.code_ligne)}<span class="nom" title="${esc(trace(x.code_ligne))}">${x.code_ligne} <span class="note">${T.cats[LIGNES[x.code_ligne].categorie]}</span></span><span class="val">${nb(x.indice_priorite, 2)}</span><span class="barre"><i style="width:${x.indice_priorite}%;background:${couleurIndice(x.indice_priorite)}"></i></span></li>`).join('');
  $('#synthese').innerHTML = insec([
    T.facts[0](pct(K.KPI1.valeur), pct(ouv('LIG-011'))),
    T.facts[1](pct(tot.s5), min(moyenne(soirV))),
    T.facts[2](nb(regression(D.releves.map(r => ({ x: 100 * r.nb_passagers / r.capacite, y: r.retard_declare_min }))).r, 4)),
    T.facts[3]()].map(x => `<li>${x}</li>`).join(''));

  /* ------------------------------------------------------------ qualité */
  const vol = (b, t) => D.volumes.find(x => x.base === b && x.tab === t).n, lots = vol('ODS', 'LotExtraction');
  const oltpLignes = somme(D.volumes.filter(x => x.base === 'OLTP'), x => x.n), dernier = D.meta.lots[D.meta.lots.length - 1];
  const STATIONS = [
    ['BI04_Urbain_OLTP', T.quality.stations[0].role, [[T.quality.stations[0].items[0], 7], [T.quality.stations[0].items[1], vol('OLTP', 'Frequentation')], [T.quality.stations[0].items[2], reseau.pax], [T.quality.stations[0].items[3], 100]], 'Pkg_01_OLTP_CSV_to_ODS'],
    ['BI04_Urbain_ODS', T.quality.stations[1].role, [[T.quality.stations[1].items[0], oltpLignes], [T.quality.stations[1].items[1], vol('ODS', 'PonctualiteExterne') / lots], [T.quality.stations[1].items[2], lots]], 'Pkg_02_ODS_to_STG'],
    ['BI04_Urbain_STG', T.quality.stations[2].role, [[T.quality.stations[2].items[0], vol('STG', 'PonctualiteRaw')], [T.quality.stations[2].items[1], vol('STG', 'PonctualiteClean')], [T.quality.stations[2].items[2], vol('STG', 'RejetQuarantaine')]], 'Pkg_03_STG_to_DWH'],
    ['BI04_Urbain_DWH', T.quality.stations[3].role, [[T.quality.stations[3].items[0], vol('DWH', 'FaitFrequentation')], [T.quality.stations[3].items[1], vol('DWH', 'FaitPonctualite')], [T.quality.stations[3].items[2], 6], [T.quality.stations[3].items[3], Object.keys(V).length]], '']];
  $('#parcours').innerHTML = STATIONS.map(s => `<div class="station"><i></i>${s[3] ? `<span class="troncon">${s[3]}</span>` : ''}<h3>${s[0]}</h3><p class="role">${s[1]}</p><ul>${s[2].map(x => `<li>${x[0]}<b>${nb(x[1])}</b></li>`).join('')}</ul></div>`).join('');
  $('#lot-info').textContent = T.quality.lot(dernier.id_lot, dernier.moteur, date(dernier.date_fin));
  const B = Object.fromEntries(V.vw_Bilan_Qualite.map(b => [b.decision, b.nb_releves])), DEC = ['VALIDE', 'CORRIGE', 'QUARANTAINE', 'REJETE'];
  const EXPL = T.quality.why;
  $('#balance').innerHTML = `<div class="balance" role="img" aria-label="${DEC.map(d => B[d] + ' ' + NOMS[d]).join(', ')}">${DEC.map(d => `<div class="d-${d.toLowerCase()}" style="flex:${B[d]} 1 0" title="${NOMS[d]}${T.colon}${B[d]}">${B[d]}</div>`).join('')}</div>
    <ul class="legende">${DEC.map(d => `<li><i class="d-${d.toLowerCase()}"></i><b>${T.quality.count(d, B[d])}</b><span>${EXPL[d]}</span></li>`).join('')}</ul>
    <p class="equation">${T.quality.equation(DEC.map(d => B[d]).join(' + '), somme(DEC, d => B[d]), B.VALIDE + B.CORRIGE)}</p>`;
  const coh = V.vw_Coherence_Retard_Horaire.find(x => x.nb_releves === 92);
  $('#incoherence').innerHTML = `<div class="deux"><div><div class="gros">${T.quality.gapValue}</div><p>${T.quality.gapText}</p></div><div><div class="gros">${T.quality.declaredValue}</div><p>${T.quality.declaredText}</p></div></div>
    <div class="balance" role="img" aria-label="${T.quality.splitAria(coh.nb_concordants, coh.nb_divergents)}"><div class="d-corrige" style="flex:${coh.nb_concordants} 1 0" title="${T.quality.agree}">${coh.nb_concordants}</div><div class="d-quarantaine" style="flex:${coh.nb_divergents} 1 0" title="${T.quality.differ}">${coh.nb_divergents}</div></div>
    <p>${T.quality.split(coh.nb_concordants, coh.nb_divergents)}</p>`;

  const A = saved ? saved.A : { dec: 'tous', q: '' }, ANO = V.vw_Anomalies_Detail.slice().sort((a, b) => a.num_ligne_csv - b.num_ligne_csv);
  $('#t-ano').innerHTML = `<thead><tr>${T.quality.cols.map((c, i) => `<th${i ? '' : ' class="n"'}>${c}</th>`).join('')}</tr></thead><tbody></tbody>`;
  function majAnomalies() {
    const q = plat(A.q.trim());
    const l = ANO.filter(x => (A.dec === 'tous' || x.decision_regle === A.dec) && plat([x.num_ligne_csv, x.ref_releve_brut, x.champ, x.valeur_brute, x.code_regle, x.regle, NOMS[x.decision_regle], x.valeur_corrigee, x.commentaire, T.rules[x.regle], T.comments[x.commentaire]].join(' ')).includes(q));
    $('#ano-compte').textContent = l.length === ANO.length ? T.quality.all(ANO.length) : T.quality.some(l.length, ANO.length);
    $('#t-ano tbody').innerHTML = l.map(x => `<tr><td class="n">${x.num_ligne_csv}</td><td class="nb">${esc(x.ref_releve_brut)}</td><td>${esc(x.champ)}</td><td>${x.valeur_brute && x.valeur_brute.trim() ? `<code>${esc(x.valeur_brute)}</code>` : x.valeur_brute ? T.quality.space : T.quality.empty}</td><td title="${esc(T.rules[x.regle] || x.regle)}"><b>${x.code_regle}</b></td><td>${badge(x.decision_regle)}</td><td>${x.valeur_corrigee ? `<code>${esc(x.valeur_corrigee)}</code>` : '–'}</td><td>${insec(esc(T.comments[x.commentaire] || x.commentaire))}</td></tr>`).join('') || `<tr><td class="vide" colspan="8">${T.quality.none}</td></tr>`;
  }
  segment('#f-decision', A.dec, v => { A.dec = v; majAnomalies(); });
  $('#q-ano').addEventListener('input', e => { A.q = e.target.value; majAnomalies(); }, vie);

  const C = D.controles, okC = C.filter(c => c.resultat === 'OK').length;
  const DOM = T.quality.domains;
  $('#ctl-titre').textContent = T.quality.controlsTitle(okC, C.length);
  $('#controles').innerHTML = Object.keys(DOM).map(k => { const l = C.filter(c => c.domaine[0] === k), ok = l.filter(c => c.resultat === 'OK').length; return `<details class="ctl"${saved && saved.ouverts.includes(k) ? ' open' : ''}><summary><span>${DOM[k]}</span><span class="badge b-${ok === l.length ? 'ok' : 'ko'}">${ICONES[ok === l.length ? 'ok' : 'ko']}${T.quality.ratio(ok, l.length)}</span></summary><div class="defile"><table class="tableau"><thead><tr>${T.quality.controlCols.map((c, i) => `<th${i === 1 || i === 2 ? ' class="n"' : ''}>${c}</th>`).join('')}</tr></thead><tbody>${l.map(c => `<tr><td>${esc(T.controls[c.controle] || c.controle)}</td><td class="n">${esc(c.attendu)}</td><td class="n">${esc(c.obtenu)}</td><td>${badge(c.resultat)}</td></tr>`).join('')}</tbody></table></div></details>`; }).join('');

  /* ------------------------------------------------------------ navigation, thème, taille */
  const VUES = ['ensemble', 'frequentation', 'ponctualite', 'priorites', 'qualite'];
  let affichee = saved ? saved.vue : null;
  function router() {
    let v = location.hash.slice(1);
    if (v === 'contenu') return;
    if (!VUES.includes(v)) v = VUES[0];
    VUES.forEach(x => { document.getElementById('v-' + x).hidden = x !== v; });
    $$('.arret').forEach(a => a.getAttribute('href') === '#' + v ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
    if (v !== affichee) scrollTo(0, 0);
    redessiner();
    onView(v, affichee); affichee = v;
  }
  addEventListener('hashchange', router, vie);

  function theme(t) {
    document.documentElement.dataset.theme = t;
    $('#btn-theme').setAttribute('aria-pressed', t === 'dark');
    $('#btn-theme span').textContent = t === 'dark' ? T.page.light : T.page.dark;
    $('#btn-theme').title = $('#btn-theme span').textContent;
    ecrire('bi04-theme', t);
    redessiner();
  }
  $('#btn-theme').addEventListener('click', () => theme(document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark'), vie);
  function replier(o) {
    $('#app').classList.toggle('replie', o);
    $('#btn-replier').setAttribute('aria-expanded', !o);
    $('#btn-replier span').textContent = o ? T.page.unfold : T.page.fold;
    $('#btn-replier').title = $('#btn-replier span').textContent;
    ecrire('bi04-menu', o ? '1' : '0');
    tailles();
  }
  const tailles = () => Object.values(cartes).forEach(c => { if (c.g && !document.getElementById(c.vue).hidden && !c.table) c.g.resize(); });
  $('#btn-replier').addEventListener('click', () => replier(!$('#app').classList.contains('replie')), vie);
  let minuterie; addEventListener('resize', () => { clearTimeout(minuterie); minuterie = setTimeout(tailles, 80); }, vie);

  replier(lire('bi04-menu') != null ? lire('bi04-menu') === '1' : innerWidth < 1100);
  if (saved) { $('#q-ligne').value = S.q; $('#q-ano').value = A.q; }
  router();
  theme(lire('bi04-theme') === 'dark' ? 'dark' : 'light');
  majFrequentation(); majPonctualite(); majPriorites(); majAnomalies();
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => { if (!fin.signal.aborted) redessiner(); });
  if (font !== POLICE) Promise.all(['400', '600'].map(p => document.fonts.load(`${p} 14px ${font}`, 'aɣḍ شبكة'))).then(() => { if (!fin.signal.aborted) redessiner(); }, () => {});

  /* point d'entrée des tests : valeurs recalculées par la page */
  window.BI04_TEST = { scores, regression, paires, P, F, agreger, stats, cartes, D };

  return {
    resize: tailles,
    /* filtres, tris et panneaux ouverts, pour les retrouver après un changement de langue */
    snapshot: () => ({ F, P, S, A, poids, vue: affichee, tables: Object.keys(cartes).filter(k => cartes[k].table), ouverts: $$('#controles details').flatMap((d, i) => d.open ? [Object.keys(DOM)[i]] : []) }),
    destroy: () => {
      fin.abort(); clearTimeout(minuterie);
      Object.values(cartes).forEach(c => { if (c.g) c.g.dispose(); c.g = null; });
      if (window.BI04_TEST && window.BI04_TEST.cartes === cartes) delete window.BI04_TEST;
    }
  };
}
