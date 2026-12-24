import "server-only";
import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";

/* Every number on the landing page comes from the files served in public/, read at build time. */

const PUBLIC = path.join(process.cwd(), "public");

interface RawData {
  lignes: { code: string; nom: string; categorie: string; longueur_km: number }[];
  mois: { num_mois: number; nb_passagers: number; courses_realisees: number; courses_annulees: number }[];
  controles: { resultat: string }[];
  volumes: { base: string; tab: string; n: number }[];
  vues: {
    vw_KPI_Synthese: { code_kpi: string; valeur: number; statut: string }[];
    vw_KPI_Par_Ligne: { code_ligne: string; kpi1_taux_occupation_pct: number; kpi3_retard_moyen_min: number }[];
    vw_Q2_Charge_Ligne: { code_ligne: string; rang_charge: number; taux_charge_pondere_pct: number; taux_charge_jours_ouvrables_pct: number }[];
    vw_Q3_Retards_Ligne_Tranche: { code_ligne: string; code_tranche: string; retard_moyen_min: number }[];
    vw_Q3b_Retards_Tranche: { code_tranche: string; retard_moyen_min: number }[];
    vw_Q4_Correlation: { ordre: number; taille_echantillon_n: number; coefficient_pearson_r: number }[];
    vw_Q5_Priorite_Ajustement: { code_ligne: string; rang_priorite: number; indice_priorite: number; classe_priorite: string }[];
    vw_Coherence_Retard_Horaire: { nb_releves: number; nb_divergents: number }[];
  };
}

const sum = (values: number[]) => values.reduce((a, b) => a + b, 0);

async function loadData(): Promise<RawData> {
  const source = await readFile(path.join(PUBLIC, "data", "dashboard_data.js"), "utf8");
  const start = source.indexOf("{", source.indexOf("window.BI04_DATA"));
  return JSON.parse(source.slice(start, source.lastIndexOf("}") + 1));
}

export async function loadFacts() {
  const data = await loadData();
  const v = data.vues;
  const month = (n: number) => sum(data.mois.filter((m) => m.num_mois === n).map((m) => m.nb_passagers));
  const kpi = (code: string) => {
    const row = v.vw_KPI_Synthese.find((k) => k.code_kpi === code)!;
    return { value: row.valeur, status: row.statut };
  };
  const oltp = (table: string) => data.volumes.find((x) => x.base === "OLTP" && x.tab === table)!.n;
  const byLoad = [...v.vw_Q2_Charge_Ligne].sort((a, b) => a.rang_charge - b.rang_charge);
  const byPriority = [...v.vw_Q5_Priorite_Ajustement].sort((a, b) => a.rang_priorite - b.rang_priorite);
  const byDelay = [...v.vw_Q3_Retards_Ligne_Tranche].sort((a, b) => b.retard_moyen_min - a.retard_moyen_min);
  const perTrip = v.vw_Q4_Correlation.find((c) => c.ordre === 1)!;
  const loaded = v.vw_Coherence_Retard_Horaire.find((c) => c.nb_releves === perTrip.taille_echantillon_n)!;

  return {
    kpi: { occupancy: kpi("KPI1"), punctuality: kpi("KPI2"), delay: kpi("KPI3"), priority: kpi("KPI4") },
    lines: data.lignes.map((l) => {
      const p = byPriority.find((x) => x.code_ligne === l.code)!;
      const k = v.vw_KPI_Par_Ligne.find((x) => x.code_ligne === l.code)!;
      return {
        code: l.code,
        number: Number(l.code.slice(-3)),
        stops: l.nom.replace(/^Ligne \d+ : /, "").split(" - "),
        km: l.longueur_km,
        occupancy: k.kpi1_taux_occupation_pct,
        delay: k.kpi3_retard_moyen_min,
        index: p.indice_priorite,
        status: p.classe_priorite,
        rank: p.rang_priorite,
      };
    }),
    volumes: {
      lines: data.lignes.length,
      stops: oltp("Arret"),
      vehicles: oltp("Vehicule"),
      trips: sum(data.mois.map((m) => m.courses_realisees + m.courses_annulees)),
      passengers: sum(data.mois.map((m) => m.nb_passagers)),
      controls: data.controles.filter((c) => c.resultat === "OK").length,
    },
    juneDrop: 100 * (1 - month(6) / month(5)),
    busiest: { code: byLoad[0].code_ligne, all: byLoad[0].taux_charge_pondere_pct, work: byLoad[0].taux_charge_jours_ouvrables_pct },
    overloaded: byLoad.filter((x) => x.taux_charge_jours_ouvrables_pct > 85).length,
    eveningDelay: v.vw_Q3b_Retards_Tranche.find((t) => t.code_tranche === "TH05")!.retard_moyen_min,
    latest: byDelay.slice(0, 2).map((x) => ({ code: x.code_ligne, delay: x.retard_moyen_min })),
    correlation: { r: perTrip.coefficient_pearson_r, n: perTrip.taille_echantillon_n },
    contradictions: loaded.nb_divergents,
    priorities: byPriority.filter((x) => x.classe_priorite === "Prioritaire").map((x) => x.code_ligne),
  };
}

export type Facts = Awaited<ReturnType<typeof loadFacts>>;

export async function loadExports() {
  const list = async (folder: string, ext: string) => (await readdir(path.join(PUBLIC, folder))).filter((f) => f.endsWith(ext)).sort();
  const files = await Promise.all(
    (await list("exports", ".csv")).map(async (name) => {
      const file = path.join(PUBLIC, "exports", name);
      const [info, text] = await Promise.all([stat(file), readFile(file, "utf8")]);
      const rows = text.split(/\r?\n/).filter((line) => line.trim()).length - 1; // header excluded
      return { name, bytes: info.size, rows };
    }),
  );
  return { files, figures: await list("figures", ".png") };
}

export type Exports = Awaited<ReturnType<typeof loadExports>>;
