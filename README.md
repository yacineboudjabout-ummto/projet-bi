# Projet BI 04 : analyse des performances d'un réseau de transport urbain

| | |
|---|---|
| Établissement | UMMTO, Faculté de Génie Électrique et d'Informatique (FGEI), Département d'Informatique |
| Formation | 4ème année ingénieur en informatique, spécialité intelligence artificielle |
| Module | Business Intelligence |
| Équipe enseignante | S. Lazib, R. Lachi |
| Projet | Projet BI 04, **Groupe 4** |
| Membres | Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil |
| Année universitaire | 2026/2027 |

> **Pour tout reproduire pas à pas sur un PC vierge : [notice de reproduction](docs/Notice_Reproduction.md).**
> Pour l'analyse et les recommandations : [rapport PDF](docs/Rapport_BI04_Transport_Urbain_Groupe4.pdf).
> Pour la soutenance : [présentation en ligne](https://presentation-bi.vercel.app/) (13 diapositives, 10 minutes).

## Résumé du projet

**Problématique.** Un opérateur de bus urbain dispose de deux sources qui ne communiquent pas : sa base opérationnelle (offre et fréquentation) et un fichier de relevés de ponctualité fourni par un prestataire. La charge des véhicules explique-t-elle les retards, et quelles lignes faut-il ajuster en priorité ?

**Réponse.**

- **La charge n'explique pas les retards** : la corrélation est quasi nulle (r = 0,0241 sur 92 courses observées).
- **Quatre lignes sont prioritaires** : LIG-011, LIG-012, LIG-002 et LIG-001. LIG-011 est à la fois la plus chargée et la plus en retard en moyenne.
- **Le fichier du prestataire est à fiabiliser** : sur 88 des 92 relevés chargés, le retard déclaré contredit les heures relevées.

| KPI | Valeur | Cible | Statut |
|---|---:|---|---|
| 1. Taux d'occupation | **72,14 %** | 60 % à 85 % | Conforme |
| 2. Ponctualité à 5 min | **29,35 %** | ≥ 80 % | Hors cible |
| 3. Retard moyen déclaré | **9,92 min** | moyenne ≤ 5 min et P90 ≤ 10 min | Hors cible |
| 4. Indice de priorité maximal | **95,20 / 100** (LIG-011) | < 40 pour toutes les lignes | Hors cible |

La fréquentation vient d'un OLTP simulé, et la ponctualité repose sur 92 relevés : voir les [limites](#10-limites).

## Sommaire

- [Résumé du projet](#résumé-du-projet)
- [Livrables et emplacements](#livrables-et-emplacements)
- [1. Démarrage rapide](#1-démarrage-rapide)
- [2. Architecture : 4 bases, puis un cube](#2-architecture--4-bases-puis-un-cube)
- [3. Organisation du dépôt](#3-organisation-du-dépôt)
- [4. Exécution manuelle (SSMS et Visual Studio)](#4-exécution-manuelle-ssms-et-visual-studio)
- [5. Méthode du Cube SSAS et connexion à Power BI Desktop](#5-méthode-du-cube-ssas-et-connexion-à-power-bi-desktop)
- [6. Tableau de bord web](#6-tableau-de-bord-web)
- [7. Environnement de référence](#7-environnement-de-référence)
- [8. Fichier source et résultats attendus](#8-fichier-source-et-résultats-attendus)
- [9. Dépannage](#9-dépannage)
- [10. Limites](#10-limites)
- [11. Second chargement incrémental (approfondissement facultatif)](#11-second-chargement-incrémental-approfondissement-facultatif)
- [12. Modèles et dictionnaire de données](#12-modèles-et-dictionnaire-de-données)
- [13. Règles de qualité DQ01 à DQ15](#13-règles-de-qualité-dq01-à-dq15)
- [14. Formules des 4 KPI](#14-formules-des-4-kpi)
- [15. Les 14 vues d'analyse](#15-les-14-vues-danalyse)
- [16. Contrôles automatiques et journaux](#16-contrôles-automatiques-et-journaux)

## Livrables et emplacements

| Livrable demandé | Emplacement dans le dépôt |
|---|---|
| Rapport | [`docs/Rapport_BI04_Transport_Urbain_Groupe4.pdf`](docs/Rapport_BI04_Transport_Urbain_Groupe4.pdf) |
| Présentation orale | [presentation-bi.vercel.app](https://presentation-bi.vercel.app/), en ligne |
| Notice de reproduction | [`docs/Notice_Reproduction.md`](docs/Notice_Reproduction.md) |
| Jeux de données | [`data/raw/`](data/raw) (fichier du prestataire, intact) et [`data/incremental/`](data/incremental) (second fichier, simulé) |
| Modèles conceptuel, relationnel et décisionnel | [`models/`](models), affichés dans la [section 12](#12-modèles-et-dictionnaire-de-données) |
| Création et alimentation de l'OLTP | [`sql/01_oltp/`](sql/01_oltp) |
| Création et alimentation de l'entrepôt | [`sql/04_dw/`](sql/04_dw) ; faits et dimensions chargés par l'ETL |
| ETL | [`ssis/BI04_Urbain_SSIS/`](ssis/BI04_Urbain_SSIS) (5 packages) et [`sql/03_stg/`](sql/03_stg) (procédures, version T-SQL) |
| Contrôles de qualité | [`sql/03_stg/`](sql/03_stg) (règles DQ) et [`sql/06_controles/`](sql/06_controles) (47 contrôles) |
| Bilan chiffré des anomalies | [Section 8](#8-fichier-source-et-résultats-attendus), [`bi.vw_Bilan_Qualite.csv`](dashboard/exports/bi.vw_Bilan_Qualite.csv) et [`bi.vw_Anomalies_Detail.csv`](dashboard/exports/bi.vw_Anomalies_Detail.csv) |
| 5 requêtes analytiques | [`sql/05_analytics/01_analytical_queries.sql`](sql/05_analytics/01_analytical_queries.sql) |
| 4 KPI | [`sql/05_analytics/02_kpis.sql`](sql/05_analytics/02_kpis.sql), formules en [section 14](#14-formules-des-4-kpi) |
| Tableau de bord | Application web [`nextjs-dashboard/`](nextjs-dashboard), version HTML de secours [`dashboard/index.html`](dashboard/index.html) et 7 figures dans [`dashboard/figures/`](dashboard/figures) |
| Cube pour Power BI | [`ssas/`](ssas) |
| Chargement incrémental (facultatif) | `Pkg_04_Incremental`, [`sql/03_stg/04_incremental.sql`](sql/03_stg/04_incremental.sql), [section 11](#11-second-chargement-incrémental-approfondissement-facultatif) |

## 1. Démarrage rapide

Copier le dossier n'importe où (disque, clé USB, chemin avec des espaces ou des accents), puis double-cliquer dans l'ordre :

| Étape | Fichier | Ce qu'il fait | Durée constatée |
|---:|---|---|---|
| 1 | `run_all_sql.bat` | Construit les 4 bases sur l'instance SQL Server | 5 s |
| 2 | `run_etl_ssis.bat --twice` | Exécute l'ETL SSIS deux fois (la 2e fois ne doit rien modifier) | 25 s |
| 3 | `run_controls.bat` | Lance les requêtes, les KPI et les 47 contrôles automatiques | 20 s (30 s dans SSMS) |
| 4 | `run_cube_ssas.bat` | Déploie et traite le cube Analysis Services pour Power BI | 10 s |
| 5 | `open_dashboard.bat` | Ouvre l'application web, ou la version HTML de secours si Node.js manque | immédiat, sauf au premier lancement |

Démonstration facultative, à lancer **en dernier** : `run_incremental.bat` charge un second fichier de relevés en mode incrémental (voir la section 11).

Aucun fichier n'est à modifier. L'instance par défaut est `localhost` ; pour une autre instance, l'ajouter en argument :

```
run_all_sql.bat .\SQLEXPRESS
run_etl_ssis.bat .\SQLEXPRESS --twice
run_controls.bat .\SQLEXPRESS
run_cube_ssas.bat .\SQLEXPRESS
```

L'option `--twice` demande un lancement depuis une invite de commandes ouverte dans le dossier. Par double-clic, lancer simplement `run_etl_ssis.bat` deux fois. L'option `--no-pause` supprime la pause finale.

L'édition Express de SQL Server ne contient ni Integration Services ni Analysis Services. Sur un poste qui n'a qu'elle, utiliser la variante T-SQL ([notice, partie 6](docs/Notice_Reproduction.md#6-variantes--t-sql-sans-ssis-instance-nommée)) et le tableau de bord web.

Le tableau de bord principal est l'application web `nextjs-dashboard/`, qui demande Node.js : voir la [section 6](#6-tableau-de-bord-web). En secours, la version HTML s'ouvre par double-clic sur `dashboard\index.html`, **sans rien installer, sans SQL Server ni connexion Internet**.

### Prérequis

- SQL Server 2025 avec le composant **Integration Services** (qui installe `dtexec`), authentification Windows. Compte `sysadmin` conseillé : `dbcreator` suffit pour construire les bases, mais pas pour donner au service Analysis Services l'accès à l'entrepôt.
- `sqlcmd`, installé avec SQL Server ou avec « Microsoft Command Line Utilities ».
- Pilote **Microsoft OLE DB Driver 19 for SQL Server** (`MSOLEDBSQL19`), installé avec SQL Server 2025.
- SSMS 22.11.0 pour l'exécution manuelle, Visual Studio 2022 avec l'extension *SQL Server Integration Services Projects* pour ouvrir les packages.
- Pour le cube : SQL Server 2025 **Analysis Services** en mode multidimensionnel, et SSMS, qui fournit l'assistant de déploiement. Pour l'ouvrir dans Visual Studio 2022 : extension *Microsoft Analysis Services Projects*.
- Power BI Desktop pour les rapports connectés au cube.
- Un navigateur récent pour le tableau de bord.
- Node.js 20.9 ou plus pour l'application web. Sans lui, la version HTML de secours s'ouvre à la place.

Le détail de chaque installation (options à cocher, vérifications) est dans la [notice, partie 2](docs/Notice_Reproduction.md#2-installation-des-logiciels).

## 2. Architecture : 4 bases, puis un cube

```
OLTP + fichier CSV ─Pkg_01─> ODS ─Pkg_02─> STG ─Pkg_03─> DWH ─traitement─> Cube SSAS ─connexion en direct─> Power BI
                                                          └──────────────> tableau de bord web
```

![Parcours des données, des sources à Power BI](models/flux_bi.png)

| Base | Schémas | Rôle | Durée de vie des données |
|---|---|---|---|
| `BI04_Urbain_OLTP` | `oltp` | Source opérationnelle simulée : 7 tables 3NF, 10 860 courses, 882 107 passagers. Aucun retard ni heure réelle. | Permanente |
| `BI04_Urbain_ODS` | `ods` | Operational Data Store : image fidèle et typée des 7 tables OLTP et image brute du fichier externe (`ods.PonctualiteExterne`), estampillées (`id_lot`, `date_extraction`, `source_systeme`, `nom_fichier_source`). | **Historisée** : chaque lot ajoute une image complète, rien n'est vidé ni corrigé |
| `BI04_Urbain_STG` | `stg`, `etl` | Staging area : données du lot en cours, contrôle qualité DQ01 à DQ15, relevés nettoyés, quarantaine et rejets ; journaux (`etl.ExecutionLog`, `etl.StepLog`, `etl.AnomalieLog`) et procédures. | **Transitoire** : `stg` est vidé au début de chaque lot |
| `BI04_Urbain_DWH` | `dw`, `bi` | Entrepôt en constellation (6 dimensions, 2 faits) et 14 vues d'analyse. | Permanente, chargée uniquement depuis `BI04_Urbain_STG` |
| `BI04_Urbain_Cube` | cube SSAS | Couche sémantique : 6 dimensions, 7 hiérarchies, KPI en MDX. Seule source de Power BI. | Retraitée depuis `BI04_Urbain_DWH` |

La différence entre ODS et staging : l'ODS garde ce que les sources ont envoyé, à chaque lot, pour l'audit et la consultation opérationnelle (vues `ods.vw_Courses_Consolidees` et `ods.vw_PonctualiteExterne_Courante`). Le staging prépare le lot en cours pour l'entrepôt et peut être vidé sans rien perdre.

Les 4 bases sont sur la même instance, avec le même classement (`SQL_Latin1_General_CP1_CI_AS`).

### Le projet SSIS

| Package | Flux de contrôle |
|---|---|
| `Pkg_00_Master` | `PRC - Detecter Serveur SQL` → `SCR - Résoudre chemin CSV` → `SQL - Ouvrir lot` → `Pkg_01` → `Pkg_02` → `Pkg_03` → `SQL - Clôturer lot` |
| `Pkg_01_OLTP_CSV_to_ODS` | `PRC - Detecter Serveur SQL` → `SCR - Résoudre chemin CSV` → `DFT - Copier référentiel OLTP` (6 tables) → `DFT - Copier Fréquentation` → `PRC - Detecter Chemin CSV` → `DFT - Extraire CSV ponctualité` (UTF-8) → `SQL - Contrôler extraction ODS` |
| `Pkg_02_ODS_to_STG` | `PRC - Detecter Serveur SQL` → `SQL - Vider staging` → `DFT - Charger référentiel en staging` → `DFT - Charger fréquentation et relevés` → `SQL - Contrôler staging` → `DFT - Contrôler qualité ponctualité` → `SQL - Bilan qualité` |
| `Pkg_03_STG_to_DWH` | `PRC - Detecter Serveur SQL` → `DFT - Charger DimLigne` / `DimTrajet` / `DimVehicule` / `DimArret` → `SQL - Journaliser dimensions` → `SQL - Charger Fait Fréquentation` → `SQL - Charger Fait Ponctualité` |

Les packages 01 à 03 contiennent aussi `SQL - Initialiser lot` et `SQL - Clôturer lot`. Lancés par le Master, ils reprennent son lot ; lancés seuls, ils ouvrent et ferment le leur. `Pkg_04_Incremental` est décrit dans la [section 11](#11-second-chargement-incrémental-approfondissement-facultatif).

- **Flux qualité** : normalisation et typage par colonnes dérivées, 5 recherches dans le référentiel du staging, règles DQ01 à DQ14, décision par relevé, puis fractionnement vers `stg.PonctualiteClean` ou `stg.RejetQuarantaine`. Une branche par règle alimente `etl.AnomalieLog`. La règle DQ15 (retard déclaré différent de l'écart horaire) pose un drapeau sans bloquer le relevé.
- **Dimensions (SCD Type 1)** : recherche sur la clé métier, insertion des nouveaux membres, mise à jour des seuls membres dont l'empreinte SHA-256 a changé.
- **Faits** : MERGE sur le grain (`etl.usp_Charger_FaitFrequentation`, `etl.usp_Charger_FaitPonctualite`).
- **Connexions** : `CM_OLTP`, `CM_ODS`, `CM_STG`, `CM_DWH` (locales à chaque package, OLE DB `MSOLEDBSQL19`, authentification Windows), pilotées par la variable `User::ServeurSQLEffectif`. Elles ne sont plus au niveau du projet, car une connexion de projet ne peut pas lire une variable de package. `CM_CSV_Ponctualite` (fichier plat, page de codes 65001) est dans `Pkg_01` ; son chemin vient de la variable `User::CheminCSVResolu`, avec `DelayValidation = True`.
- **Erreurs** : le gestionnaire `OnError` de chaque package écrit dans `etl.ErreurLog` et passe le lot à `ECHEC`.
- **Sécurité** : `ProtectionLevel = DontSaveSensitive`, aucun mot de passe.

### Comment le CSV est retrouvé sur n'importe quel PC

Le Script Task C# essaie dans l'ordre :

1. le chemin absolu du paramètre `CheminCSV` (c'est ce que transmet `run_etl_ssis.bat`) ;
2. la variable d'environnement `BI04_ROOT` ;
3. le dossier courant et celui de l'application, puis jusqu'à 6 dossiers parents ;
4. le dossier enregistré par `run_all_sql.bat` dans `BI04_Urbain_STG.etl.Parametre`. C'est le cas de l'exécution dans Visual Studio, dont le dossier courant n'est pas celui du projet.

Si le fichier reste introuvable, la tâche affiche la liste des emplacements vérifiés et passe au rouge, mais le package continue : la recherche de secours ci-dessous prend le relais.

### Auto-détection de secours (serveur SQL et CSV)

Deux tâches PowerShell intégrées aux packages évitent de modifier les paramètres avant un **F5** dans Visual Studio. Elles fonctionnent **en secours** : une valeur configurée qui marche est toujours gardée.

| Tâche | Packages | Valeur gardée si elle est valide | Sinon |
|---|---|---|---|
| `PRC - Detecter Serveur SQL` | tous, première tâche | `ServeurSQL`, si les 4 bases y sont accessibles | Instances locales du registre (64 et 32 bits), `localhost`, `.`, `(local)`, `(localdb)\MSSQLLocalDB` : la première en version 2016 ou plus qui contient les 4 bases, à défaut la première compatible |
| `PRC - Detecter Chemin CSV` | `Pkg_01`, `Pkg_04`, juste avant la lecture du fichier | `User::CheminCSVResolu`, si le fichier existe | Recherche du fichier sur 3 niveaux : dossier courant, Bureau, Téléchargements, Documents, OneDrive, profil, puis disques fixes. Un fichier rangé dans le même sous-dossier (`raw`, `incremental`) est préféré |

Les deux tâches ont été **testées sous Windows**. Chacune est limitée à 60 s et échoue (code 1) si rien ne convient. L'auto-détection ne crée pas les bases : `run_all_sql.bat` reste nécessaire une fois par poste. Si plusieurs copies du projet sont sur le poste, la première trouvée est utilisée ; pour en imposer une, renseigner `CheminCSV` ou `BI04_ROOT`.

Les deux fichiers `.ispac` de `ssis\deploy` datent d'avant cet ajout. Les lanceurs `.bat` n'en ont pas besoin, puisqu'ils transmettent l'instance et le chemin. Pour les mettre à jour : **Générer** dans Visual Studio, puis copier `bin\Development\BI04_Urbain_SSIS.ispac`.

## 3. Organisation du dépôt

```
BI04-Transport-Urbain-Groupe4-UMMTO/
├── run_all_sql.bat, run_etl_ssis.bat, run_controls.bat, run_cube_ssas.bat, open_dashboard.bat
├── run_incremental.bat                            démonstration facultative du chargement incrémental
├── data/raw/releves_ponctualite_externes.csv      fichier du prestataire, copie octet pour octet
├── data/incremental/                              second fichier simulé (15 relevés), pour la démonstration
├── sql/
│   ├── 00_run_all_sqlcmd.sql                      construction des 4 bases
│   ├── 06_run_after_ssis_sqlcmd.sql               requêtes, KPI et contrôles
│   ├── 07_run_reference_tsql_sqlcmd.sql           même pipeline en T-SQL, sans SSIS
│   ├── 08_ssas_acces_lecture.sql                  lecture seule de l'entrepôt pour le service SSAS
│   ├── 09_run_incremental_sqlcmd.sql              incrémental facultatif, version T-SQL sans SSIS
│   ├── 00_setup/       bases, schémas, nettoyage sûr
│   ├── 01_oltp/        création et alimentation de l'OLTP
│   ├── 02_ods/         tables historisées de l'ODS
│   ├── 03_stg/         staging, journaux, procédures ETL, version T-SQL de référence
│   ├── 04_dw/          entrepôt et dimensions statiques
│   ├── 05_analytics/   requêtes Q1 à Q5, KPI, 14 vues bi.vw_*
│   └── 06_controles/   47 contrôles automatiques et bilan
├── ssis/
│   ├── BI04_Urbain_SSIS.sln                       solution Visual Studio 2022
│   ├── BI04_Urbain_SSIS/                          4 packages du chargement complet et Pkg_04_Incremental
│   ├── deploy/BI04_Urbain_SSIS.ispac              projet compilé, utilisé par run_etl_ssis.bat
│   └── deploy/BI04_Urbain_SSIS_Incremental.ispac  même projet avec Pkg_04, utilisé par run_incremental.bat
├── ssas/
│   ├── BI04_Urbain_Cube.sln                       solution Visual Studio 2022 (Analysis Services)
│   ├── BI04_Urbain_Cube/                          source, vue de source, 6 dimensions, cube, rôle Lecture
│   └── deploy/                                    cube compilé (assistant de déploiement) et script XMLA pour SSMS
├── dashboard/
│   ├── index.html                                 version HTML de secours (hors ligne)
│   ├── assets/                                    styles, code, Apache ECharts et police Barlow (licences incluses)
│   ├── data/dashboard_data.js                     données de l'entrepôt embarquées
│   ├── exports/                                   14 vues, 2 extractions détaillées et les contrôles, en CSV
│   └── figures/                                   7 figures PNG
├── nextjs-dashboard/
│   ├── scripts/ouvrir.mjs                         démarrage de l'application, utilisé par open_dashboard.bat
│   ├── src/app/                                   pages : présentation, tableau de bord, exports
│   ├── src/dashboard/                             moteur des graphiques, dérivé de dashboard/assets/app.js
│   ├── src/locales/                               textes en français, anglais, arabe et kabyle
│   └── public/                                    copies à l'identique des données, exports, figures et modèles
├── models/                                        MCD, MLD, constellation, flux de données
├── docs/                                          rapport PDF, notice de reproduction, complément sur l'incrémental
└── ssis_sauvegarde_avant_autodetection/           copie de ssis/ et du README avant l'auto-détection
```

`ssis_sauvegarde_avant_autodetection/` n'est utilisé par aucun lanceur. Il permet de revenir à la version précédente des packages, dont les 4 connexions SQL étaient au niveau du projet.

## 4. Exécution manuelle (SSMS et Visual Studio)

Version détaillée, clic par clic : [notice, partie 5](docs/Notice_Reproduction.md#5-exécution-manuelle-dans-ssms-et-visual-studio).

**Construire les bases, dans SSMS 22.11.0**

1. Ouvrir `sql\00_run_all_sqlcmd.sql` et activer **Requête → Mode SQLCMD**.
2. Décommenter la ligne `:setvar RootDir` en haut du script et y écrire le chemin du dossier, entre guillemets. Remettre la ligne en commentaire ensuite : elle prime sur l'option `-v` des lanceurs.
3. Appuyer sur **F5**.

**Exécuter l'ETL, dans Visual Studio 2022**

4. Ouvrir `ssis\BI04_Urbain_SSIS.sln`.
5. Rien à configurer : l'instance locale est détectée. Pour imposer une instance, ou en utiliser une distante, changer `ServeurSQL` dans **Project.params**.
6. Clic droit sur **Pkg_00_Master.dtsx** → **Exécuter le package**. Toutes les tâches passent au vert.
7. Arrêter le débogage et recommencer une fois.

**Contrôler, dans SSMS 22.11.0**

8. Ouvrir `sql\06_run_after_ssis_sqlcmd.sql` en Mode SQLCMD, renseigner `RootDir` comme à l'étape 2, puis **F5**. La synthèse affiche `nb_controles = 47`, `nb_ok = 47`, `nb_ko = 0`.

**Sans Integration Services** : la version T-SQL de référence exécute le même pipeline avec les mêmes règles. Depuis une invite de commandes ouverte dans le dossier :

```
sqlcmd -S localhost -E -C -f 65001 -b -v RootDir="%CD%" -i sql\07_run_reference_tsql_sqlcmd.sql
```

Les sommes de contrôle de fin de lot (`etl.EtatLot`) sont identiques à celles de SSIS sur les 8 objets comparés.

Le pipeline est rejouable : un nouveau lot ajoute une image à l'ODS, recharge le staging et ne modifie rien dans l'entrepôt si les sources n'ont pas changé.

## 5. Méthode du Cube SSAS et connexion à Power BI Desktop

Le cube `BI04_Transport_Urbain` contient deux groupes de mesures, `Fait Frequentation` et `Fait Ponctualite`, et six dimensions.

| Dimension | Hiérarchies |
|---|---|
| Date | Calendrier : Année → Semestre → Trimestre → Mois → Jour ; Semaine ISO : Année → Semaine → Jour |
| Ligne | Réseau : Réseau → Catégorie → Ligne |
| Trajet | Service : Catégorie → Ligne → Trajet |
| Tranche horaire | Période : Demi-journée → Période (pointe ou creuse) → Tranche |
| Vehicule | Parc : Parc → Type de véhicule → Véhicule |
| Arret | Zone : Réseau → Zone tarifaire → Arrêt |

**Pourquoi un cube ?** Les KPI sont définis une seule fois et partagés par tous les rapports. Un taux reste un rapport de sommes à tous les niveaux, jamais une somme de taux. Les agrégats et l'actualisation sont gérés une seule fois, côté serveur.

**Étape 1 : déployer et traiter le cube.** Trois possibilités :

- **Lanceur** : `run_cube_ssas.bat`. Il donne d'abord au service SSAS la lecture seule de l'entrepôt.
- **SSMS** : exécuter `sql\08_ssas_acces_lecture.sql` sur le moteur SQL, puis se connecter à *Analysis Services*, ouvrir `ssas\deploy\BI04_Urbain_Cube.xmla` et appuyer sur **F5**.
- **Visual Studio 2022** : exécuter le même script SQL, ouvrir `ssas\BI04_Urbain_Cube.sln`, vérifier dans les propriétés du projet que *Serveur* vaut `localhost`, puis **Déployer**. Le traitement complet est lancé automatiquement. Demande une extension Analysis Services récente (voir la section 9, Dépannage).

**Étape 2 : connecter Power BI Desktop.** Accueil → Obtenir les données → Base de données → **Base de données SQL Server Analysis Services**. Serveur : `localhost`. Choisir **Connexion en direct**, puis le cube `BI04_Transport_Urbain`.

**Étape 3 : placer les champs.**

| Visuel | Champs du cube | Valeur attendue |
|---|---|---|
| 4 cartes KPI | `Taux Occupation %`, `Taux Ponctualite 5 min %`, `Retard Moyen Declare min`, `Indice Priorite Ajustement` | 72,14 ; 29,35 ; 9,92 ; 95,20 |
| Courbe mensuelle (Q1) | `nb_passagers` par Date, Calendrier, niveau Mois | juin : 128 453 |
| Barres horizontales (Q2) | `Taux Occupation %` par Code ligne, lignes constantes à 60 et 85 | LIG-011 : 81,34 |
| Colonnes (Q3) | `Retard Moyen Declare min` et `Ecart Horaire Moyen HR-HP min` par Tranche | pointe du soir : 11,00 et 10,00 |
| Nuage de points (Q4) | X : `Taux Occupation %` ; Y : `Retard Moyen Declare min` ; détails : Code trajet et Jour | 92 points ; `Correlation Occupation Retard` : 0,0241 |
| Tableau classé (Q5) | `Indice Priorite Ajustement` par Code ligne, tri décroissant | LIG-011, LIG-012, LIG-002, LIG-001 |

Au-dessus du niveau ligne, `Indice Priorite Ajustement` renvoie l'indice le plus élevé des lignes concernées.

Toutes les valeurs attendues, visuel par visuel : [notice, partie 7](docs/Notice_Reproduction.md#7-cube-ssas-puis-power-bi).

## 6. Tableau de bord web

Le tableau de bord principal est l'**application web** Next.js. La **version HTML** d'origine est gardée en secours. Les deux montrent les mêmes données, avec les mêmes calculs.

| | Application web (principale) | Version HTML (secours) |
|---|---|---|
| Emplacement | `nextjs-dashboard/` | `dashboard/` |
| Ouverture | Double-clic sur `open_dashboard.bat` | Double-clic sur `dashboard\index.html` |
| À installer | Node.js 20.9 ou plus | Rien |
| Contenu | Les cinq vues, une page de présentation et une page d'exports | Les cinq vues |
| Langues | Français, anglais, arabe et kabyle | Français |

### Les cinq vues

| Vue | Contenu |
|---|---|
| Vue d'ensemble | 4 KPI avec cibles, évolution mensuelle, 4 lignes prioritaires, synthèse |
| Fréquentation | Filtres par type de journée, catégorie et ligne ; variation de juin ; occupation avec repères 60 % et 85 % |
| Ponctualité et corrélation | Bascule « retard déclaré » / « écart horaire HR−HP », retards par tranche et par ligne, nuage occupation × retard |
| Priorités et recommandations | Simulateur de pondération de l'indice, classement triable des 12 lignes, recommandations R1 à R4 |
| Qualité et pipeline ETL | Parcours OLTP → ODS → STG → DWH, bilan des relevés, 12 anomalies, 47 contrôles |

Chaque graphique peut s'afficher en tableau et s'enregistrer en PNG. Le site montre les données de l'exécution de référence, enregistrées dans `dashboard/data/dashboard_data.js`. Il ne se connecte pas à SQL Server.

L'application web lit ses propres copies, dans `nextjs-dashboard/public/`. Si les données ou les exports de `dashboard/` changent, il faut les y recopier.

### Lancer l'application web

`open_dashboard.bat` s'occupe de tout :

1. au premier lancement, il installe les dépendances et compile l'application : il faut une connexion Internet ;
2. ensuite, il démarre l'application et ouvre le navigateur, même sans Internet ;
3. si Node.js manque ou si l'application ne démarre pas, il ouvre la version HTML de secours.

Laisser sa fenêtre ouverte : la fermer arrête l'application. `open_dashboard.bat --html` ouvre directement la version de secours.

**Avant une présentation**, lancer `open_dashboard.bat` une première fois, avec Internet, sur le PC qui servira.

Sous Linux ou macOS, depuis `nextjs-dashboard/` : `npm run ouvrir`. Pour modifier le code : `npm install`, puis `npm run dev`. Une fois les modifications finies, lancer `npm run build` pour que `open_dashboard.bat` les prenne en compte.

Les pages sont `/` (présentation), `/dashboard` (les cinq vues) et `/exports` (17 fichiers CSV et 7 figures). La langue se choisit en haut de chaque page.

## 7. Environnement de référence

| Composant | Version |
|---|---|
| Moteur | Microsoft SQL Server 2025 (RTM-GDR) (KB5136058) - 17.0.1165.4 (X64) — Standard Developer Edition (64-bit) on Windows 10 Pro 10.0 <X64> (Build 26200: ) (Hypervisor) |
| SQL Server Management Studio | 22.11.0+169.12306.390 |
| SMO | 18.100.11.38+a7a8a372e66f0b388295b3ecd6554ce2013b91d6 |
| T-SQL Parser | 18.0.9.0+740ec0cc0a5ea2281e2b5e36f24186cd68ee000c |
| Outils clients Analysis Services | 22.1.17.0 |
| MDS | 6.1.6+b862260e80dd3d159b812cbe5c51b933fe348afe |
| DacFX | 170.5.96.0+734bf28f08f22c5b8c346dc5eb7137b4593b6a07 |
| .NET Framework | 4.0.30319.42000 |
| Visual Studio | Visual Studio Community 2022 (17.14) avec l'extension SQL Server Integration Services Projects ; projet SSIS ciblant `SQLServer2025` |
| Integration Services | `DTExec` 17.0 (SQL Server 2025) ; fournisseur OLE DB `MSOLEDBSQL19` |
| Analysis Services | 17.0.25.223, mode multidimensionnel ; projet cube compilé avec Visual Studio 2022 |
| Application web | Next.js 16.5.3, React 19.3.1 ; Node.js 20.9 ou plus |
| Système | Windows 11, noyau 10.0.26200 |

Le T-SQL n'utilise que des fonctionnalités disponibles depuis SQL Server 2019 (`TRY_CONVERT`, `PERCENTILE_CONT`, `CHOOSE`, `MERGE`, `GROUPING SETS`, `LAG`, `THROW`, `CONCAT`, `HASHBYTES`) : les scripts SQL sont rétrocompatibles SQL Server 2019 / 2022 / 2025. Le projet SSIS cible SQL Server 2025. Pour l'exécuter avec SQL Server 2022, changer `TargetServerVersion` dans les propriétés du projet Visual Studio, puis régénérer.

### Ce qui a été exécuté, ce qui reste à confirmer

Exécuté et vérifié sur une instance locale SQL Server 2025 (17.0.1165.4) :

- **Lanceurs** : `run_all_sql.bat`, `run_etl_ssis.bat --twice` et `run_controls.bat`, depuis ce dossier et depuis une copie placée dans un dossier dont le nom contient des espaces, un accent et une apostrophe. 47 contrôles conformes sur 47.
- **SSMS 22** (Mode SQLCMD) : `00_run_all_sqlcmd.sql` puis `06_run_after_ssis_sqlcmd.sql` exécutés sans erreur, tous les contrôles OK.
- **Visual Studio 2022** : `Pkg_00_Master` exécuté deux fois depuis le concepteur (bouton Démarrer), toutes les tâches au vert. Le CSV est retrouvé sans rien configurer.
- **Autre instance** : chaîne complète sur SQL Server 2019 LocalDB, sans `sqlcmd` ni `dtexec` dans le PATH. Mêmes KPI, 47 contrôles conformes.
- **Cube SSAS** : compilé dans Visual Studio 2022, déployé et traité sur SSAS 2025 par `run_cube_ssas.bat` et par le script XMLA. Requêtes MDX comparées aux vues SQL : KPI, 12 lignes, 6 mois et tranches horaires identiques.
- **Recherche du CSV** : les 4 cas ci-dessus et le cas « fichier introuvable ».
- **Tableau de bord**, version HTML : ouvert en `file://`, réseau coupé, dans Microsoft Edge et Google Chrome ; 57 tests d'interface, aucune erreur JavaScript.

**Application web, testée sous Linux** avec Node.js 22.22, dans Chromium 159 et Firefox 154, aux formats ordinateur et téléphone. En français, le contenu et les réglages des graphiques sont identiques à ceux de la version HTML sur 99 comparaisons. Une fois compilée, elle fonctionne réseau coupé.

**Testé sous Windows par l'équipe** : l'auto-détection du serveur SQL et du CSV, `Pkg_04_Incremental` et `run_incremental.bat`.

**Restent à confirmer** : la connexion en direct depuis Power BI Desktop, qui n'est pas installé sur le poste de référence, et un essai sur un second PC. Pour l'application web : un essai sous Windows, y compris de `open_dashboard.bat`, et dans d'autres navigateurs, et la relecture de l'arabe et du kabyle par des locuteurs natifs.

Pour valider les 5 packages sans les exécuter, faire **Générer** dans Visual Studio, puis, depuis une invite de commandes ouverte dans ce dossier :

```
for %P in (Pkg_00_Master Pkg_01_OLTP_CSV_to_ODS Pkg_02_ODS_to_STG Pkg_03_STG_to_DWH Pkg_04_Incremental) do dtexec /Validate /Project "ssis\BI04_Urbain_SSIS\bin\Development\BI04_Urbain_SSIS.ispac" /Package "%P.dtsx"
```

Sur le poste de référence, la commande **Déployer** de Visual Studio échoue, car l'extension installée (17.0.39.18) ne reconnaît pas l'édition Standard Developer de SQL Server 2025. Mettre l'extension à jour, ou utiliser le lanceur ou SSMS, qui fonctionnent.

## 8. Fichier source et résultats attendus

| Élément | Valeur |
|---|---|
| Fichier | `data/raw/releves_ponctualite_externes.csv` (UTF-8 avec BOM, séparateur `;`, CRLF, 1 en-tête et 100 relevés) |
| Taille | 5 959 octets |
| SHA-256 | `6b4ca1c278bb53686067b9ea8b8c11645f216e8d89965bd4f150042765d587e2` |
| Extraction | Recopié sans transformation dans `ods.PonctualiteExterne`, lignes numérotées 2 à 101. Volumes, empreinte (4 913 caractères) et accents contrôlés (erreur 50002 sinon). |

Balance du lot ETL (vue `bi.vw_Bilan_Qualite`) :

| Décision | Relevés | Destination |
|---|---:|---|
| VALIDE | 87 | `dw.FaitPonctualite` |
| CORRIGE | 5 | `dw.FaitPonctualite` (`flag_donnee_corrigee = 1`) |
| QUARANTAINE | 6 | `stg.RejetQuarantaine` |
| REJETE | 2 | `stg.RejetQuarantaine` |
| **Total** | **100** | **92 chargés** |

Cohérence `Retard_Minutes` / (`Heure_Reelle` − `Heure_Prevue`) sur les 92 relevés chargés : **4 concordants, 88 divergents** (`flag_incoherence_retard_horaire = 1`).

- L'écart horaire calculé vaut 10 minutes pour tous les relevés, alors que le retard déclaré varie de 0 à 20 minutes.
- Les deux valeurs sont conservées (`retard_declare_min`, `ecart_horaire_calcule_min`).
- Les KPI de ponctualité utilisent le retard déclaré, avec une sensibilité calculée sur l'écart horaire.

Les tables `oltp.*` ne contiennent **aucune** colonne de retard ni d'heure réelle : ces mesures proviennent exclusivement du fichier externe (contrôle C).

### Résultats principaux

| KPI | Valeur | Cible | Statut |
|---|---:|---|---|
| KPI1 Taux d'occupation moyen pondéré | 72,14 % | 60 % à 85 % | Conforme |
| KPI2 Ponctualité à 5 min | 29,35 % | ≥ 80 % | Hors cible |
| KPI3 Retard moyen déclaré | 9,92 min (médiane 10, P90 18) | moyenne ≤ 5 min et P90 ≤ 10 min | Hors cible |
| KPI4 Indice de priorité maximal | 95,20 / 100 (LIG-011) | < 40 | Hors cible |

Sources : `bi.vw_KPI_Synthese`, `bi.vw_KPI_Par_Ligne`. Le détail figure dans le rapport (`docs/`) et le tableau de bord (`dashboard/` ou `nextjs-dashboard/`).

**Charge des lignes (question 2).** Sur l'ensemble des journées, aucune ligne ne dépasse 85 %. En jours ouvrables, cinq lignes dépassent ce seuil : LIG-011, LIG-002, LIG-001, LIG-006 et LIG-004.

![Taux de charge pondéré par ligne, toutes journées et jours ouvrables](dashboard/figures/fig02_taux_charge_ligne.png)

**Retards par ligne et tranche horaire (question 3).** Les deux retards moyens les plus élevés sont en pointe du soir : LIG-011 (12,40 min) et LIG-012 (12,29 min). Chaque ligne n'est observée qu'à une seule heure : l'effet de la ligne et celui de l'heure ne peuvent pas être séparés.

![Retards déclarés par ligne et tranche horaire : moyenne, médiane et 90e centile](dashboard/figures/fig03_retards_ligne_tranche.png)

**Lignes à ajuster (question 5).** Le trait à 60 marque le seuil « prioritaire », celui à 40 le seuil « à surveiller ».

![Indice de priorité d'ajustement par ligne](dashboard/figures/fig05_indice_priorite.png)

Les 7 figures sont dans [`dashboard/figures/`](dashboard/figures).

## 9. Dépannage

Le dépannage étape par étape est dans la [notice, partie 10](docs/Notice_Reproduction.md#10-dépannage-remise-à-zéro-désinstallation-et-glossaire).

| Symptôme | Cause probable | Solution |
|---|---|---|
| `run_all_sql.bat` : connexion impossible | Service arrêté, ou instance nommée | Démarrer le service SQL Server, ou indiquer l'instance : `run_all_sql.bat .\SQLEXPRESS` |
| `run_etl_ssis.bat` : dtexec introuvable | Integration Services non installé | Ajouter le composant avec le programme d'installation de SQL Server 2025, exécuter le package dans Visual Studio, ou utiliser la version T-SQL de référence |
| dtexec : version du package non prise en charge | dtexec d'une version antérieure à 17.0 | Installer Integration Services 2025, ou changer `TargetServerVersion` et régénérer le projet |
| SSIS : fournisseur `MSOLEDBSQL19.1` non inscrit | Pilote absent | Installer « Microsoft OLE DB Driver 19 for SQL Server ». À défaut, remplacer `MSOLEDBSQL19.1` par `MSOLEDBSQL.1` dans les connexions `CM_*` des 5 packages, puis régénérer |
| SSIS : `PRC - Detecter Serveur SQL` échoue (code 1) | Aucune instance locale 2016 ou plus joignable | Démarrer le service SQL Server, ou renseigner `ServeurSQL` dans **Project.params** |
| SSIS : `PRC - Detecter Chemin CSV` échoue (code 1) | Fichier absent, ou à plus de 3 niveaux des dossiers parcourus | Relancer `run_all_sql.bat`, ou définir `BI04_ROOT` avec le chemin du dossier |
| `:setvar` ou `:r` signalés en erreur | Mode SQLCMD non activé | Requête → Mode SQLCMD |
| SSMS : la variable `RootDir` n'est pas définie | Ligne `:setvar` restée en commentaire | La décommenter et renseigner le chemin |
| `:r` : fichier introuvable avec `$(RootDir)` affiché tel quel | Variable placée entre guillemets | Garder l'écriture `:r $(RootDir)"\sql\..."` : ni `sqlcmd` ni SSMS ne remplacent une variable entre guillemets |
| `Msg 262` ou `Msg 916` | Droits insuffisants | Se connecter avec un compte `sysadmin` ou `dbcreator` |
| Erreur `50001`, `50002` ou `50003` | Extraction OLTP, CSV ou chargement du staging incomplets | Lire `BI04_Urbain_STG.etl.StepLog` et `etl.ErreurLog`, puis relancer l'ETL |
| Erreur `50030` (lot parent inconnu) | Package enfant lancé avec un `IdLot` différent de 0 | Laisser `IdLot = 0` pour une exécution isolée |
| Erreur `50099` en fin de contrôle | Un contrôle est KO, souvent parce que l'ETL n'a tourné qu'une fois | Lire la colonne `resultat` ; exécuter l'ETL deux fois |
| Visual Studio : « The current edition 'StandardDeveloper64' … is not supported by the client » au déploiement du cube | Extension Analysis Services trop ancienne | Mettre l'extension à jour, ou utiliser `run_cube_ssas.bat` ou le script XMLA dans SSMS |
| Traitement du cube : échec de l'ouverture de session de `NT Service\MSSQLServerOLAPService` | Le service SSAS n'a pas accès à l'entrepôt | Exécuter `sql\08_ssas_acces_lecture.sql` sur le moteur SQL |
| Power BI affiche d'anciennes valeurs | L'entrepôt a changé depuis le dernier traitement | Relancer `run_cube_ssas.bat`, puis Actualiser |
| Avertissement SSIS sur les compteurs de performance | dtexec lancé sans droits administrateur | Sans effet sur les données |

## 10. Limites

- n = 92 relevés chargés, un seul arrêt de contrôle et un seul horaire par relevé : les indicateurs par ligne reposent sur 5 à 10 relevés.
- Incohérence systématique du fichier : écart horaire constant de 10 min contre un retard déclaré de 0 à 20 min sur 88 des 92 relevés.
- Corrélation n'est pas causalité : r = 0,0241 (course, n = 92) et r = 0,0865 (ligne, n = 12).
- Date `04/05/2026` (PON-034) ambiguë : la convention française JJ/MM/AAAA est retenue (4 mai 2026), l'hypothèse MM/JJ donnerait le 5 avril.
- Fréquentation, capacités et horaires proviennent d'un OLTP simulé de façon déterministe (hypothèses H1 à H8 documentées dans `sql/01_oltp/02_seed_oltp.sql`).
- Les packages SSIS n'utilisent pas de transaction distribuée (MSDTC). Chaque étape est rejouable : en cas d'échec, le lot est marqué `ECHEC` et une nouvelle exécution de `Pkg_00_Master` rétablit un état cohérent.

## 11. Second chargement incrémental (approfondissement facultatif)

L'énoncé (section 5) permet de présenter un second chargement incrémental. Il est réalisé par un package SSIS distinct, `Pkg_04_Incremental`. Les packages 00 à 03, le fichier brut et les 47 contrôles ne changent pas.

```
run_incremental.bat
run_incremental.bat .\SQLEXPRESS
run_incremental.bat --tsql
```

L'option `--tsql` exécute la version T-SQL équivalente, sans Integration Services.

À lancer après `run_controls.bat`. Le lanceur charge `data/incremental/releves_ponctualite_externes_lot2.csv`, le rejoue une fois, puis exécute 11 contrôles. Ce fichier de 15 relevés est **simulé par l'équipe** : il ne vient pas du prestataire.

**Flux de contrôle de `Pkg_04_Incremental`** : `PRC - Detecter Serveur SQL` → `SQL - Résoudre chemin CSV` → `SQL - Ouvrir lot` → `PRC - Detecter Chemin CSV` → `DFT - Extraire CSV incrément` → `SQL - Détecter delta` → `SQL - Contrôler qualité delta` → `SQL - Charger Fait Ponctualité` → `SQL - Clôturer lot`.

**Dans Visual Studio 2022** : exécuter d'abord `sql\03_stg\04_incremental.sql` dans SSMS (il crée les procédures), puis clic droit sur `Pkg_04_Incremental.dtsx` → **Exécuter le package**. Le paramètre `CheminIncrement` peut rester vide : le dossier du projet est lu dans `etl.Parametre`.

**Principe.** Le fichier est copié brut dans l'ODS. L'empreinte SHA-256 de chaque relevé est comparée à la dernière version reçue de la même référence. Seuls les relevés nouveaux ou modifiés passent en staging, puis par les règles DQ (version T-SQL de référence) et le `MERGE` du chargement complet.

| Type | Condition | Traitement |
|---|---|---|
| `INCHANGE` | Déjà dans l'entrepôt, contenu identique | Ignoré |
| `MODIFIE` | Déjà dans l'entrepôt, contenu différent | Contrôlé, puis mis à jour |
| `NOUVEAU` | Absent de l'entrepôt (jamais reçu, ou écarté auparavant) | Contrôlé, puis inséré |

**Résultats attendus**

| | Premier passage | Rejeu |
|---|---:|---:|
| Relevés reçus | 15 | 15 |
| Inchangés, ignorés | 2 | 14 |
| Insérés | 10 | 0 |
| Mis à jour (PON-003) | 1 | 0 |
| Quarantaine (PON-004, conflit de clé) | 1 | 0 |
| Rejetés (PON-107, hors période) | 1 | 1 |
| Relevés dans `dw.FaitPonctualite` | 102 | 102 |

Le retard moyen passe de 9,92 à 9,64 min et la ponctualité à 5 min de 29,35 % à 30,39 %. Le détail par relevé est dans `BI04_Urbain_STG.etl.DeltaReleve`.

**Retour à l'état de référence** : `run_all_sql.bat`, puis `run_etl_ssis.bat --twice`. C'est nécessaire avant de relancer `run_controls.bat`, qui attend 92 relevés. Le tableau de bord web et le rapport présentent toujours l'état de référence.

**Limites**

- L'incrémental porte sur les relevés externes. La fréquentation reste en chargement complet : la période est close au 30 juin 2026 et l'OLTP n'a pas de date de modification.
- Un relevé absent du second fichier n'est pas supprimé de l'entrepôt.
- Un chargement complet lancé ensuite réapplique le fichier d'origine : PON-003 reprend sa valeur initiale.

**État** : `Pkg_04_Incremental` et `run_incremental.bat` ont été **testés sous Windows**. Le lanceur vérifie lui-même les résultats attendus : il s'arrête en erreur (`50098`) si un des 11 contrôles échoue.

En cas d'échec du seul fichier `.ispac`, régénérer le projet dans Visual Studio et copier le résultat dans `ssis\deploy\BI04_Urbain_SSIS_Incremental.ispac`.

## 12. Modèles et dictionnaire de données

### Modèle conceptuel (MCD) et modèle relationnel (MLD) de l'OLTP

![MCD du système opérationnel](models/mcd_oltp.png)

![MLD relationnel 3NF de BI04_Urbain_OLTP](models/mld_oltp.png)

### Tables de l'OLTP (`BI04_Urbain_OLTP`, schéma `oltp`)

| Table | Une ligne représente | Clé primaire | Clés étrangères et unicité | Attributs principaux | Lignes |
|---|---|---|---|---|---:|
| `Ligne` | Une ligne de bus | `code_ligne` (`LIG-nnn`) | `nom_ligne` unique | catégorie, longueur (km), date de mise en service, active | 12 |
| `Arret` | Un arrêt | `code_arret` (`ARR-nnn`) | `nom_arret` unique | zone tarifaire, type d'arrêt | 8 |
| `TypeVehicule` | Un modèle de bus | `code_type` (`ART`, `STD`, `MID`) | `libelle_type` unique | capacité totale (150, 100, 60), places assises | 3 |
| `Vehicule` | Un bus | `code_vehicule` (`VEH-nnn`) | → `TypeVehicule` | énergie, année de mise en service, titulaire ou réserve | 66 |
| `Trajet` | Un service récurrent d'une ligne | `code_trajet` (`TRJ-nnn`) | → `Ligne`, → `Vehicule` (titulaire) ; (ligne, rang) unique | rang du service, heure de départ, actif | 60 |
| `HorairePlanifie` | Un passage prévu d'un trajet à un arrêt | `id_horaire` | → `Trajet`, → `Arret` ; (trajet, ordre) et (trajet, arrêt) uniques | ordre, heure prévue, point de contrôle | 180 |
| `Frequentation` | L'exécution d'un trajet à une date | `id_frequentation` | → `Trajet`, → `Vehicule` (réel) ; (trajet, date) unique | statut `REALISE` ou `ANNULE`, passagers, motif d'annulation | 10 860 |

L'OLTP ne contient aucun retard ni aucune heure réelle : ces données viennent uniquement du fichier externe.

### Modèle en constellation (`BI04_Urbain_DWH`, schéma `dw`)

![Modèle en constellation : 2 faits, 4 dimensions conformes, 2 dimensions spécifiques](models/dw_constellation.png)

**Pourquoi deux faits ?** Les deux processus n'ont pas le même grain. Dans un fait unique, il faudrait répéter les passagers d'une course sur plusieurs relevés, ou perdre les 10 768 courses sans relevé.

#### Tables de faits

| | `dw.FaitFrequentation` | `dw.FaitPonctualite` |
|---|---|---|
| **Processus** | Exécution des courses | Contrôle de ponctualité |
| **Grain** | 1 trajet × 1 date | 1 relevé valide ou corrigé |
| **Lignes** | 10 860 | 92 |
| **Clé du grain** | `sk_trajet`, `sk_date` (unique) | `bk_ref_releve` (unique) |
| **Dimensions** | Date, Ligne, Trajet, Tranche horaire, Véhicule | Date, Ligne, Trajet, Tranche horaire, Arrêt |
| **Mesures additives** | `nb_passagers`, `capacite_vehicule`, `capacite_realisee`, `nb_trajets_planifies`, `nb_trajets_realises`, `nb_trajets_annules` | `nb_releves` |
| **Mesures à analyser en moyenne** | | `retard_declare_min`, `ecart_horaire_calcule_min` |
| **Drapeaux (0 ou 1)** | `flag_surcharge_85`, `flag_surcharge_100` | `flag_ponctuel_5min`, `flag_ponctuel_10min`, `flag_ponctuel_15min`, `flag_incoherence_retard_horaire`, `flag_donnee_corrigee` |
| **Traçabilité** | `bk_id_frequentation`, `id_lot_etl` | `num_ligne_csv`, `heure_prevue`, `heure_reelle`, `id_lot_etl` |

Un taux n'est jamais stocké ni additionné : il est recalculé comme un rapport de sommes.

#### Dimensions

| Dimension | Type | Une ligne représente | Clé métier | Attributs principaux | Membres (hors `-1`) |
|---|---|---|---|---|---:|
| `dw.DimDate` | Conforme | Un jour | `sk_date` (`AAAAMMJJ`) | mois, trimestre, semestre, semaine ISO, week-end, férié, type de jour | 181 |
| `dw.DimLigne` | Conforme | Une ligne | `bk_code_ligne` | nom, catégorie, réseau, longueur, arrêt et heure de contrôle | 12 |
| `dw.DimTrajet` | Conforme | Un trajet | `bk_code_trajet` | ligne, catégorie, rang, heure de départ, heure au contrôle | 60 |
| `dw.DimTrancheHoraire` | Conforme | Une tranche horaire | `code_tranche` (`TH01` à `TH06`) | bornes, période (pointe ou creuse), demi-journée | 6 |
| `dw.DimVehicule` | Spécifique | Un véhicule | `bk_code_vehicule` | type, capacité, énergie, classe d'âge, statut | 66 |
| `dw.DimArret` | Spécifique | Un arrêt | `bk_code_arret` | nom, zone tarifaire, type, point de contrôle | 8 |

- **Clés** : `sk_…` est la clé de substitution, `bk_…` la clé métier de la source.
- **Membre inconnu** : chaque dimension contient la ligne `-1`. Une course annulée, sans véhicule, y est rattachée : aucune clé étrangère n'est nulle.
- **Mise à jour** : `DimLigne`, `DimTrajet`, `DimVehicule` et `DimArret` sont chargées par l'ETL en SCD Type 1. `DimDate` et `DimTrancheHoraire` sont fixes, créées par `sql/04_dw/02_populate_static_dims.sql`.

## 13. Règles de qualité DQ01 à DQ15

Le catalogue est dans `BI04_Urbain_STG.etl.RegleQualite`. Pour chaque relevé, la décision la plus sévère l'emporte : **REJETE > QUARANTAINE > CORRIGE**. Un relevé sans anomalie est VALIDE.

| Code | Champ | Règle | Décision | Lignes du fichier |
|---|---|---|---|---:|
| DQ01 | `Ref_Releve` | Même référence portée par plusieurs relevés distincts | QUARANTAINE | 2 |
| DQ02 | `Ref_Trajet` | Référence avec espaces ou minuscules : nettoyée | CORRIGE | 1 |
| DQ03 | `Ref_Trajet` | Trajet absent du référentiel (hors `TRJ-001` à `TRJ-060`) | REJETE | 1 |
| DQ04 | `Code_Ligne` | Code vide, trajet valide : ligne déduite du trajet | CORRIGE | 1 |
| DQ05 | `Code_Ligne` | Code absent du référentiel (hors `LIG-001` à `LIG-012`) | QUARANTAINE | 1 |
| DQ06 | `Code_Ligne` | Code valide, mais différent de la ligne du trajet | QUARANTAINE | 0 |
| DQ07 | `Date_Releve` | Date valide dans un autre format : convertie en `AAAA-MM-JJ` | CORRIGE | 3 |
| DQ08 | `Date_Releve` | Date impossible ou illisible | REJETE | 1 |
| DQ09 | `Date_Releve` | Date hors du 01/01/2026 au 30/06/2026 | REJETE | 0 |
| DQ10 | `Arret` | Arrêt manquant ou absent du référentiel | QUARANTAINE | 1 |
| DQ11 | Heures | Heure prévue ou réelle invalide (`HH:MM` attendu) | QUARANTAINE | 1 |
| DQ12 | `Retard_Minutes` | Retard manquant, non numérique ou négatif | QUARANTAINE | 1 |
| DQ13 | Trajet + date | Course absente de l'OLTP ou annulée | QUARANTAINE | 0 |
| DQ14 | Arrêt + heure | Arrêt ou heure différents du point de contrôle prévu | QUARANTAINE | 0 |
| DQ15 | `Retard_Minutes` | Retard déclaré différent de l'écart horaire : relevé chargé avec un drapeau | SIGNALE | 88 (relevés chargés) |

Les règles DQ01 à DQ14 touchent 13 lignes du fichier, soit 12 anomalies : les deux lignes de DQ01 forment un seul conflit de référence.

**Comment la décision est choisie :**

- **Corriger** : la bonne valeur est certaine, par exemple une ligne déduite de son trajet.
- **Mettre en quarantaine** : la donnée est douteuse, mais le prestataire peut encore la préciser.
- **Rejeter** : le relevé ne peut être rattaché à aucun trajet ou à aucune date de la période.

## 14. Formules des 4 KPI

| KPI | Formule SQL | Mesure du cube |
|---|---|---|
| 1. Taux d'occupation | `100 × SUM(nb_passagers) / SUM(capacite_realisee)` | `Taux Occupation %` |
| 2. Ponctualité à 5 min | `100 × SUM(flag_ponctuel_5min) / SUM(nb_releves)` | `Taux Ponctualite 5 min %` |
| 3. Retard moyen déclaré | `AVG(retard_declare_min)`, avec médiane et P90 (`PERCENTILE_CONT`) | `Retard Moyen Declare min` |
| 4. Indice de priorité | Voir ci-dessous | `Indice Priorite Ajustement` |

**Indice de priorité.** Pour chaque ligne :

```
indice = 100 × ( 0,30 × charge normalisée
               + 0,20 × part normalisée des courses remplies à 85 % ou plus
               + 0,30 × part normalisée des relevés à plus de 5 min
               + 0,20 × retard moyen normalisé )

valeur normalisée = (valeur de la ligne − minimum des 12 lignes) / (maximum − minimum)
```

| Indice | Classe |
|---|---|
| 60 ou plus | Prioritaire |
| de 40 à moins de 60 | À surveiller |
| moins de 40 | Satisfaisant |

**Exemple, LIG-011.** Elle a le maximum du réseau pour la charge, les courses remplies à 85 % et le retard moyen : trois valeurs normalisées à 1. Sa part de retards de plus de 5 min est de 80 %, pour un minimum de 50 % et un maximum de 85,71 % : (80 − 50) / (85,71 − 50) = 0,84. L'indice vaut donc 100 × (0,30 + 0,20 + 0,30 × 0,84 + 0,20) = **95,20**.

L'indice est relatif : il classe les 12 lignes entre elles. Les poids sont un choix de l'équipe, à valider avec l'exploitant. Le tableau de bord web permet de les modifier.

## 15. Les 14 vues d'analyse

Elles sont dans `BI04_Urbain_DWH`, schéma `bi`, et créées par [`sql/05_analytics/03_bi_views.sql`](sql/05_analytics/03_bi_views.sql). Chacune est exportée en CSV dans [`dashboard/exports/`](dashboard/exports).

| Vue | Question à laquelle elle répond | Lignes |
|---|---|---:|
| `bi.vw_Q1_Frequentation_Ligne_Mois` | Comment évolue la fréquentation par ligne et par mois ? | 91 |
| `bi.vw_Q1b_Frequentation_Type_Jour` | Quel est l'effet du week-end et des jours fériés, ligne par ligne ? | 36 |
| `bi.vw_Q2_Charge_Ligne` | Quelles lignes sont les plus chargées ? | 12 |
| `bi.vw_Q3_Retards_Ligne_Tranche` | Comment se répartissent les retards par ligne et tranche horaire ? | 12 |
| `bi.vw_Q3b_Retards_Tranche` | Quelle tranche horaire est la plus pénalisée ? | 4 |
| `bi.vw_Q4_Paires_Course` | Pour chaque course observée, quels sont l'occupation et le retard ? | 92 |
| `bi.vw_Q4_Correlation` | La charge et le retard sont-ils liés ? | 4 |
| `bi.vw_Q4_Classes_Occupation` | Le retard change-t-il selon le niveau de remplissage ? | 4 |
| `bi.vw_Q5_Priorite_Ajustement` | Quelles lignes faut-il ajuster en priorité ? | 12 |
| `bi.vw_KPI_Synthese` | Les 4 KPI atteignent-ils leur cible ? | 4 |
| `bi.vw_KPI_Par_Ligne` | Que valent les KPI pour chaque ligne ? | 12 |
| `bi.vw_Bilan_Qualite` | Combien de relevés sont valides, corrigés, en quarantaine ou rejetés ? | 5 |
| `bi.vw_Anomalies_Detail` | Quelle anomalie, sur quelle ligne du fichier, et quelle décision ? | 13 |
| `bi.vw_Coherence_Retard_Horaire` | Le retard déclaré correspond-il aux heures relevées ? | 2 |

Le nombre de lignes est celui de l'état de référence.

## 16. Contrôles automatiques et journaux

### Les 47 contrôles

`run_controls.bat` compare 47 valeurs obtenues à 47 valeurs attendues. Un seul écart arrête le script (erreur `50099`). Le résultat de référence est dans [`controles_automatises.csv`](dashboard/exports/controles_automatises.csv).

| Famille | Nombre | Ce qu'elle prouve |
|---|---:|---|
| **A. Bilan** | 8 | Aucun relevé n'est perdu : 87 + 5 + 6 + 2 = 100, dont 92 chargés |
| **B. Retard et écart horaire** | 6 | L'incohérence du fichier est mesurée (4 concordants, 88 divergents) et le retard déclaré n'est jamais remplacé |
| **C. Intégrité** | 16 | Deux faits seulement, pas de doublon, pas de clé inconnue, aucun retard dans l'OLTP, passagers identiques de l'OLTP à l'entrepôt |
| **D. Reproductibilité** | 7 | Le second lot n'insère et ne modifie rien ; 8 objets ont la même somme de contrôle |
| **E. Quatre bases** | 10 | OLTP = ODS = staging, et l'entrepôt ne lit jamais l'OLTP ni l'ODS |

### Tables de journalisation

Elles sont dans `BI04_Urbain_STG`, schéma `etl`.

| Table | Une ligne par | Sert à répondre à |
|---|---|---|
| `etl.ExecutionLog` | lot | Le chargement a-t-il réussi ? Combien de relevés dans chaque décision ? |
| `etl.StepLog` | étape d'un lot (23 par lot complet) | Combien de lignes lues, insérées, mises à jour, écartées ? |
| `etl.AnomalieLog` | anomalie | Quelle règle, quelle valeur brute, quelle correction ? |
| `etl.ErreurLog` | erreur technique | Quelle tâche SSIS a échoué, et pourquoi ? |
| `etl.EtatLot` | objet contrôlé (8 par lot) | Deux lots donnent-ils exactement le même résultat ? |
| `etl.RegleQualite` | règle DQ | Que vérifie chaque code, avec quelle décision ? |
| `etl.Parametre` | paramètre | Où est le dossier du projet ? |
| `etl.DeltaReleve` | relevé reçu en incrémental | Nouveau, modifié ou inchangé ? (créée par le chargement incrémental) |

**Comment les lire**, dans cet ordre :

1. `etl.ExecutionLog` : le `statut` doit être `SUCCES`. `ECHEC` signale une erreur.
2. En cas d'échec, `etl.ErreurLog` donne la tâche et le message.
3. `etl.StepLog` montre la dernière étape atteinte et les volumes.
4. `etl.AnomalieLog` explique le sort de chaque relevé écarté ou corrigé.

```sql
-- État des derniers lots
SELECT TOP (5) id_lot, statut, moteur, nb_lignes_source, nb_valides, nb_corrigees, nb_quarantaine, nb_rejetees, nb_chargees_fait
FROM BI04_Urbain_STG.etl.ExecutionLog ORDER BY id_lot DESC;

-- Volumes du dernier lot, étape par étape
SELECT etape, objet_cible, nb_lues, nb_inserees, nb_mises_a_jour, nb_rejetees, message
FROM BI04_Urbain_STG.etl.StepLog
WHERE id_lot = (SELECT MAX(id_lot) FROM BI04_Urbain_STG.etl.ExecutionLog)
ORDER BY id_etape;
```
