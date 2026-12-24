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

## 1. Démarrage rapide

Copier le dossier n'importe où (disque, clé USB, chemin avec des espaces ou des accents), puis double-cliquer dans l'ordre :

| Étape | Fichier | Ce qu'il fait | Durée constatée |
|---:|---|---|---|
| 1 | `run_all_sql.bat` | Construit les 4 bases sur l'instance SQL Server | 5 s |
| 2 | `run_etl_ssis.bat --twice` | Exécute l'ETL SSIS deux fois (la 2e fois ne doit rien modifier) | 25 s |
| 3 | `run_controls.bat` | Lance les requêtes, les KPI et les 47 contrôles automatiques | 20 s (30 s dans SSMS) |
| 4 | `run_cube_ssas.bat` | Déploie et traite le cube Analysis Services pour Power BI | 10 s |
| 5 | `open_dashboard.bat` | Ouvre le tableau de bord web | immédiat |

Démonstration facultative, à lancer **en dernier** : `run_incremental.bat` charge un second fichier de relevés en mode incrémental (voir la section 11).

Aucun fichier n'est à modifier. L'instance par défaut est `localhost` ; pour une autre instance, l'ajouter en argument :

```
run_all_sql.bat .\SQLEXPRESS
run_etl_ssis.bat .\SQLEXPRESS --twice
run_controls.bat .\SQLEXPRESS
run_cube_ssas.bat .\SQLEXPRESS
```

L'option `--twice` demande un lancement depuis une invite de commandes ouverte dans le dossier. Par double-clic, lancer simplement `run_etl_ssis.bat` deux fois. L'option `--no-pause` supprime la pause finale.

Le tableau de bord s'ouvre aussi par double-clic sur `dashboard\index.html`, **sans SQL Server ni connexion Internet**.

### Prérequis

- SQL Server 2025 avec le composant **Integration Services** (qui installe `dtexec`), authentification Windows, compte `sysadmin` ou `dbcreator`.
- `sqlcmd`, installé avec SQL Server ou avec « Microsoft Command Line Utilities ».
- Pilote **Microsoft OLE DB Driver 19 for SQL Server** (`MSOLEDBSQL19`), installé avec SQL Server 2025.
- SSMS 22.11.0 pour l'exécution manuelle, Visual Studio 2022 avec l'extension *SQL Server Integration Services Projects* pour ouvrir les packages.
- Pour le cube : SQL Server 2025 **Analysis Services** en mode multidimensionnel, et SSMS, qui fournit l'assistant de déploiement. Pour l'ouvrir dans Visual Studio 2022 : extension *Microsoft Analysis Services Projects*.
- Power BI Desktop pour les rapports connectés au cube.
- Un navigateur récent pour le tableau de bord.

## 2. Architecture : 4 bases, puis un cube

```
OLTP + fichier CSV ─Pkg_01─> ODS ─Pkg_02─> STG ─Pkg_03─> DWH ─traitement─> Cube SSAS ─connexion en direct─> Power BI
                                                          └──────────────> tableau de bord web
```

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
| `Pkg_00_Master` | `SCR - Résoudre chemin CSV` → `SQL - Ouvrir lot` → `Pkg_01` → `Pkg_02` → `Pkg_03` → `SQL - Clôturer lot` |
| `Pkg_01_OLTP_CSV_to_ODS` | `SCR - Résoudre chemin CSV` → `DFT - Copier référentiel OLTP` (6 tables) → `DFT - Copier Fréquentation` → `DFT - Extraire CSV ponctualité` (UTF-8) → `SQL - Contrôler extraction ODS` |
| `Pkg_02_ODS_to_STG` | `SQL - Vider staging` → `DFT - Charger référentiel en staging` → `DFT - Charger fréquentation et relevés` → `SQL - Contrôler staging` → `DFT - Contrôler qualité ponctualité` → `SQL - Bilan qualité` |
| `Pkg_03_STG_to_DWH` | `DFT - Charger DimLigne` / `DimTrajet` / `DimVehicule` / `DimArret` → `SQL - Journaliser dimensions` → `SQL - Charger Fait Fréquentation` → `SQL - Charger Fait Ponctualité` |

- **Flux qualité** : normalisation et typage par colonnes dérivées, 5 recherches dans le référentiel du staging, règles DQ01 à DQ14, décision par relevé, puis fractionnement vers `stg.PonctualiteClean` ou `stg.RejetQuarantaine`. Une branche par règle alimente `etl.AnomalieLog`. La règle DQ15 (retard déclaré différent de l'écart horaire) pose un drapeau sans bloquer le relevé.
- **Dimensions (SCD Type 1)** : recherche sur la clé métier, insertion des nouveaux membres, mise à jour des seuls membres dont l'empreinte SHA-256 a changé.
- **Faits** : MERGE sur le grain (`etl.usp_Charger_FaitFrequentation`, `etl.usp_Charger_FaitPonctualite`).
- **Connexions** : `CM_OLTP`, `CM_ODS`, `CM_STG`, `CM_DWH` (projet, OLE DB `MSOLEDBSQL19`, authentification Windows), pilotées par le paramètre `ServeurSQL`. `CM_CSV_Ponctualite` (fichier plat, page de codes 65001) est dans `Pkg_01` ; son chemin vient de la variable calculée par le Script Task, avec `DelayValidation = True`.
- **Erreurs** : le gestionnaire `OnError` de chaque package écrit dans `etl.ErreurLog` et passe le lot à `ECHEC`.
- **Sécurité** : `ProtectionLevel = DontSaveSensitive`, aucun mot de passe.

### Comment le CSV est retrouvé sur n'importe quel PC

Le Script Task C# essaie dans l'ordre :

1. le chemin absolu du paramètre `CheminCSV` (c'est ce que transmet `run_etl_ssis.bat`) ;
2. la variable d'environnement `BI04_ROOT` ;
3. le dossier courant et celui de l'application, puis jusqu'à 6 dossiers parents ;
4. le dossier enregistré par `run_all_sql.bat` dans `BI04_Urbain_STG.etl.Parametre`. C'est le cas de l'exécution dans Visual Studio, dont le dossier courant n'est pas celui du projet.

Si le fichier reste introuvable, la tâche échoue et affiche la liste des emplacements vérifiés.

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
│   ├── index.html                                 tableau de bord web (hors ligne)
│   ├── assets/                                    styles, code, Apache ECharts et police Barlow (licences incluses)
│   ├── data/dashboard_data.js                     données de l'entrepôt embarquées
│   ├── exports/                                   14 vues, 2 extractions détaillées et les contrôles, en CSV
│   └── figures/                                   7 figures PNG
├── models/                                        MCD, MLD, constellation, flux de données
└── docs/                                          rapport PDF
```

## 4. Exécution manuelle (SSMS et Visual Studio)

**Construire les bases, dans SSMS 22.11.0**

1. Ouvrir `sql\00_run_all_sqlcmd.sql` et activer **Requête → Mode SQLCMD**.
2. Décommenter la ligne `:setvar RootDir` en haut du script et y écrire le chemin du dossier, entre guillemets. Remettre la ligne en commentaire ensuite : elle prime sur l'option `-v` des lanceurs.
3. Appuyer sur **F5**.

**Exécuter l'ETL, dans Visual Studio 2022**

4. Ouvrir `ssis\BI04_Urbain_SSIS.sln`.
5. Si l'instance n'est pas `localhost`, changer `ServeurSQL` dans **Project.params**.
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

## 6. Tableau de bord web

| Vue | Contenu |
|---|---|
| Vue d'ensemble | 4 KPI avec cibles, évolution mensuelle, 4 lignes prioritaires, synthèse |
| Fréquentation | Filtres par type de journée, catégorie et ligne ; variation de juin ; occupation avec repères 60 % et 85 % |
| Ponctualité et corrélation | Bascule « retard déclaré » / « écart horaire HR−HP », retards par tranche et par ligne, nuage occupation × retard |
| Priorités et recommandations | Simulateur de pondération de l'indice, classement triable des 12 lignes, recommandations R1 à R4 |
| Qualité et pipeline ETL | Parcours OLTP → ODS → STG → DWH, bilan des relevés, 12 anomalies, 47 contrôles |

Chaque graphique peut s'afficher en tableau et s'enregistrer en PNG. Le site montre les données de l'exécution de référence, enregistrées dans `dashboard/data/dashboard_data.js`. Il ne se connecte pas à SQL Server.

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
- **Tableau de bord** : ouvert en `file://`, réseau coupé, dans Microsoft Edge et Google Chrome ; 57 tests d'interface, aucune erreur JavaScript.

**Restent à confirmer par l'équipe** : la connexion en direct depuis Power BI Desktop, qui n'est pas installé sur ce poste, et un essai sur un second PC.

Sur ce poste, la commande **Déployer** de Visual Studio échoue, car l'extension installée (17.0.39.18) ne reconnaît pas l'édition Standard Developer de SQL Server 2025. Mettre l'extension à jour, ou utiliser le lanceur ou SSMS, qui fonctionnent.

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
| KPI3 Retard moyen déclaré | 9,92 min (médiane 10, P90 18) | ≤ 5 min | Hors cible |
| KPI4 Indice de priorité maximal | 95,20 / 100 (LIG-011) | < 40 | Hors cible |

Sources : `bi.vw_KPI_Synthese`, `bi.vw_KPI_Par_Ligne`. Le détail figure dans le rapport (`docs/`) et le tableau de bord (`dashboard/`).

## 9. Dépannage

| Symptôme | Cause probable | Solution |
|---|---|---|
| `run_all_sql.bat` : connexion impossible | Service arrêté, ou instance nommée | Démarrer le service SQL Server, ou indiquer l'instance : `run_all_sql.bat .\SQLEXPRESS` |
| `run_etl_ssis.bat` : dtexec introuvable | Integration Services non installé | Ajouter le composant avec le programme d'installation de SQL Server 2025, exécuter le package dans Visual Studio, ou utiliser la version T-SQL de référence |
| dtexec : version du package non prise en charge | dtexec d'une version antérieure à 17.0 | Installer Integration Services 2025, ou changer `TargetServerVersion` et régénérer le projet |
| SSIS : fournisseur `MSOLEDBSQL19.1` non inscrit | Pilote absent | Installer « Microsoft OLE DB Driver 19 for SQL Server ». À défaut, remplacer `MSOLEDBSQL19.1` par `MSOLEDBSQL.1` dans les 4 fichiers `.conmgr`, puis régénérer |
| SSIS : fichier CSV introuvable | Dossier déplacé depuis la construction des bases | Relancer `run_all_sql.bat`, ou définir `BI04_ROOT` avec le chemin du dossier |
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

**Flux de contrôle de `Pkg_04_Incremental`** : `SQL - Résoudre chemin CSV` → `SQL - Ouvrir lot` → `DFT - Extraire CSV incrément` → `SQL - Détecter delta` → `SQL - Contrôler qualité delta` → `SQL - Charger Fait Ponctualité` → `SQL - Clôturer lot`.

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
- **À confirmer par l'équipe** : l'ouverture et l'exécution de `Pkg_04_Incremental`, écrit à partir de `Pkg_01` sans Visual Studio, et celle des scripts sur SQL Server. En cas d'échec du seul fichier `.ispac`, régénérer le projet dans Visual Studio et copier le résultat dans `ssis\deploy\BI04_Urbain_SSIS_Incremental.ispac`. Les résultats attendus viennent d'une simulation Python des mêmes règles, qui retrouve aussi les chiffres du chargement complet.
