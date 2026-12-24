// Ouvre l'application web : installe et compile si besoin, démarre le serveur, puis lance le navigateur.
// Utilisé par open_dashboard.bat, qui ouvre la version HTML de secours si ce script finit avec un code d'erreur.
// Options : --sans-navigateur ; variable PORT pour changer le premier port essayé (3000 par défaut).
import { spawn, spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import net from "node:net";
import path from "node:path";
import { fileURLToPath } from "node:url";

const APP = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const NEXT = path.join(APP, "node_modules", "next", "dist", "bin", "next");
// localhost et non 127.0.0.1 : un serveur « npm run dev » déjà ouvert refuse ses scripts à toute autre adresse.
const HOTE = "localhost";
const PREMIER = Number(process.env.PORT) || 3000;
const PORTS = Array.from({ length: 11 }, (_, i) => PREMIER + i);
const attendre = (ms) => new Promise((r) => setTimeout(r, ms));
const adresse = (port) => `http://${HOTE}:${port}`;

function echec(message) {
  console.error(`[ERREUR] ${message}`);
  process.exit(1);
}

function navigateur(url) {
  if (process.argv.includes("--sans-navigateur")) return;
  const [cmd, args] = process.platform === "win32" ? ["cmd", ["/c", "start", "", url]] : [process.platform === "darwin" ? "open" : "xdg-open", [url]];
  const p = spawn(cmd, args, { stdio: "ignore", detached: true });
  p.on("error", () => console.log(`Ouvrir cette adresse dans un navigateur : ${url}`));
  p.unref();
}

const occupe = (port) =>
  new Promise((r) => {
    const s = net.connect({ port, host: HOTE, timeout: 800 });
    s.once("connect", () => { s.destroy(); r(true); });
    s.once("timeout", () => { s.destroy(); r(true); });
    s.once("error", () => r(false));
  });

async function repond(port) {
  try {
    const signal = AbortSignal.timeout(5000);
    const page = await fetch(adresse(port), { signal });
    const html = await page.text();
    if (!page.ok || !html.includes("<title>Présentation du projet BI 04")) return false;
    // Une page sans ses scripts s'affiche presque vide : vérifier qu'ils arrivent aussi.
    const script = html.match(/\/_next\/static\/[^"]+\.js[^"]*/)?.[0];
    return !!script && (await fetch(adresse(port) + script, { signal, headers: { referer: adresse(port) } })).ok;
  } catch {
    return false;
  }
}

/* ---- 1. version de Node.js ---- */
const [majeure, mineure] = process.versions.node.split(".").map(Number);
if (majeure < 20 || (majeure === 20 && mineure < 9)) echec(`Node.js 20.9 ou plus est nécessaire (version installée : ${process.versions.node}).`);

/* ---- 2. déjà ouverte ? sinon, premier port libre ---- */
const libres = [];
for (const port of PORTS) {
  if (!(await occupe(port))) libres.push(port);
  else if (await repond(port)) {
    console.log(`L'application est déjà ouverte : ${adresse(port)}`);
    navigateur(adresse(port));
    process.exit(0);
  }
}
if (!libres.length) echec(`Aucun port libre entre ${PORTS[0]} et ${PORTS.at(-1)}.`);
const port = libres[0];

/* ---- 3. dépendances, propres à chaque système : un node_modules copié depuis un autre PC est complété ---- */
const moteur = `swc-${process.platform}-${process.arch}`;
const dossier = path.join(APP, "node_modules", "@next");
const installe = () => existsSync(NEXT) && existsSync(dossier) && readdirSync(dossier).some((d) => d.startsWith(moteur));
if (!installe()) {
  console.log("Premier lancement : installation des dépendances (connexion Internet nécessaire)...");
  // Peu de nouvelles tentatives : sans Internet, la version de secours doit s'ouvrir vite.
  spawnSync("npm install --no-audit --no-fund --loglevel=error --fetch-retries=1 --fetch-retry-mintimeout=1000 --fetch-retry-maxtimeout=2000", { cwd: APP, stdio: "inherit", shell: true });
  if (!installe()) echec("L'installation des dépendances a échoué. Vérifier la connexion Internet.");
}

/* ---- 4. compilation, à refaire si le dossier a été déplacé ou copié ---- */
function compile() {
  try {
    const { appDir } = JSON.parse(readFileSync(path.join(APP, ".next", "required-server-files.json"), "utf8"));
    return existsSync(path.join(APP, ".next", "BUILD_ID")) && path.relative(appDir, APP) === "";
  } catch {
    return false;
  }
}
if (!compile()) {
  console.log("Compilation de l'application (une seule fois)...");
  const r = spawnSync(process.execPath, [NEXT, "build"], { cwd: APP, stdio: "inherit" });
  if (r.status !== 0 || !compile()) echec("La compilation a échoué.");
}

/* ---- 5. démarrage ---- */
let prete = false;
const serveur = spawn(process.execPath, [NEXT, "start", "-p", String(port), "-H", HOTE], { cwd: APP, stdio: ["ignore", "ignore", "inherit"] });
serveur.on("error", (e) => echec(e.message));
serveur.on("exit", () => (prete ? process.exit(0) : echec("Le serveur s'est arrêté avant d'être prêt.")));
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => { prete = true; serveur.kill(); });

for (let i = 0; i < 120 && !prete; i++) {
  if (await repond(port)) prete = true;
  else await attendre(500);
}
if (!prete) {
  serveur.removeAllListeners("exit");
  serveur.kill();
  echec("L'application ne répond pas.");
}
console.log(`\nApplication ouverte : ${adresse(port)}\nLaisser cette fenêtre ouverte. Pour arrêter : Ctrl+C, ou fermer la fenêtre.`);
navigateur(adresse(port));
