# Notice de reproduction : projet BI 04, transport urbain (Groupe 4)

Cette notice s'adresse à une personne qui n'a jamais vu le projet et qui part d'un PC Windows vierge. En la suivant dans l'ordre, elle obtient les mêmes bases, le même cube et les mêmes chiffres que nous.

La présentation générale du projet, le dictionnaire de données et les règles de qualité sont dans le [README](../README.md). L'analyse des résultats est dans le [rapport](Rapport_BI04_Transport_Urbain_Groupe4.pdf), et la soutenance dans la [présentation en ligne](https://presentation-bi.vercel.app/).

## Sommaire

- [1. But, résultat final et parcours](#1-but-résultat-final-et-parcours)
- [2. Installation des logiciels](#2-installation-des-logiciels)
- [3. Préparation](#3-préparation)
- [4. Exécution avec les lanceurs .bat](#4-exécution-avec-les-lanceurs-bat)
- [5. Exécution manuelle dans SSMS et Visual Studio](#5-exécution-manuelle-dans-ssms-et-visual-studio)
- [6. Variantes : T-SQL sans SSIS, instance nommée](#6-variantes--t-sql-sans-ssis-instance-nommée)
- [7. Cube SSAS, puis Power BI](#7-cube-ssas-puis-power-bi)
- [8. Chargement incrémental facultatif](#8-chargement-incrémental-facultatif)
- [9. Fiche de validation](#9-fiche-de-validation)
- [10. Dépannage, remise à zéro, désinstallation et glossaire](#10-dépannage-remise-à-zéro-désinstallation-et-glossaire)

**Conventions**

- Les commandes se tapent dans une **invite de commandes** (`cmd`), pas dans PowerShell : la syntaxe est différente.
- `localhost` désigne l'instance SQL Server par défaut. Pour une instance nommée, voir la [partie 6](#62-instance-nommée).
- « Testé sous Windows » : l'étape a été exécutée par l'équipe. « À confirmer » : l'étape est prévue, mais personne ne l'a encore vérifiée.

---

## 1. But, résultat final et parcours

### 1.1 Ce que l'on reproduit

Le projet croise deux sources, la base opérationnelle d'un réseau de bus (OLTP) et un fichier CSV de relevés de ponctualité, pour répondre à une question : **la charge des véhicules explique-t-elle les retards, et quelles lignes ajuster en priorité ?**

À la fin du parcours complet, le poste contient :

- 4 bases SQL Server : `BI04_Urbain_OLTP`, `BI04_Urbain_ODS`, `BI04_Urbain_STG`, `BI04_Urbain_DWH` ;
- 1 cube Analysis Services : `BI04_Transport_Urbain`, dans la base `BI04_Urbain_Cube` ;
- 47 contrôles automatiques au vert et les 4 KPI du rapport : 72,14 %, 29,35 %, 9,92 min et 95,20 ;
- le tableau de bord web, et la possibilité de créer un rapport Power BI sur le cube.

### 1.2 Choisir son parcours

| Parcours | Pour qui | À installer | Étapes |
|---|---|---|---|
| **Minimal** | Voir les résultats sans rien construire | Node.js et un navigateur récent | Parties 2.8 et 3.1, puis double-clic sur `open_dashboard.bat` |
| **Secours** | La même chose, sans rien installer | Un navigateur récent | Partie 3.1, puis double-clic sur `dashboard\index.html` |
| **Complet, avec les lanceurs** | Reproduire toute la chaîne | SQL Server 2025 (moteur, Integration Services, Analysis Services), OLE DB 19, `sqlcmd`, SSMS | Parties 2, 3, 4, puis 9 |
| **Complet, à la main** | Comprendre et montrer chaque étape | Le même, plus Visual Studio 2022 et ses extensions | Parties 2, 3, 5, 7, puis 9 |
| **Sans SSIS** | Poste sans Integration Services | Moteur SQL Server et `sqlcmd` | Parties 2, 3, 6.1, puis 9 |

### 1.3 Durée

Durées constatées sur le poste de référence, une fois les logiciels installés :

| Étape | Durée |
|---|---|
| `run_all_sql.bat` | 5 s |
| `run_etl_ssis.bat --twice` | 25 s |
| `run_controls.bat` | 20 s (30 s dans SSMS) |
| `run_cube_ssas.bat` | 10 s |
| `open_dashboard.bat` | immédiat, sauf au premier lancement de l'application web |

La partie la plus longue est l'installation des logiciels. Nous ne l'avons pas chronométrée : elle dépend surtout de la connexion Internet.

La chaîne a été exécutée sous Windows par l'équipe. Un essai sur un second PC reste à confirmer : si vous suivez cette notice sur un autre poste, la [fiche de validation](#9-fiche-de-validation) sert de compte rendu.

---

## 2. Installation des logiciels

Installer dans l'ordre ci-dessous. Les noms de boutons sont donnés en français ; ils peuvent varier légèrement selon la langue et la version de l'installateur.

### 2.1 Vue d'ensemble

| Ordre | Logiciel | Version de référence | Obligatoire ? | Sert à |
|---:|---|---|---|---|
| 1 | SQL Server 2025, moteur | 17.0.1165.4, édition Standard Developer | Oui | Les 4 bases |
| 1 | SQL Server 2025, Integration Services | `DTExec` 17.0 | Oui, sauf variante T-SQL | L'ETL |
| 1 | SQL Server 2025, Analysis Services | 17.0.25.223, mode multidimensionnel | Pour le cube et Power BI | Le cube |
| 2 | Pilote Microsoft OLE DB Driver 19 | fournisseur `MSOLEDBSQL19` | Oui pour SSIS et le cube | Les connexions |
| 3 | `sqlcmd`, version ODBC | installé avec SQL Server | Oui pour les lanceurs | Exécuter les scripts |
| 4 | SQL Server Management Studio (SSMS) | 22.11.0 | Pour le cube et l'exécution manuelle | Requêtes, déploiement du cube |
| 5 | Visual Studio Community 2022 et ses extensions | 17.14 | Facultatif | Ouvrir les packages et le cube |
| 6 | Power BI Desktop | aucune : absent du poste de référence | Facultatif | Rapport sur le cube |
| 7 | Node.js | 20.9 ou plus | Recommandé | Le tableau de bord (application web) |

Matériel et système : processeur 64 bits, Windows 10 ou plus récent, .NET Framework 4.7.2, au moins 6 Go libres pour SQL Server et 4 Go de mémoire recommandés ([exigences Microsoft](https://learn.microsoft.com/en-us/sql/sql-server/install/hardware-and-software-requirements-for-installing-sql-server-2025?view=sql-server-ver17)). Le poste de référence est sous Windows 11 (10.0.26200).

### 2.2 SQL Server 2025 : moteur, Integration Services, Analysis Services

1. Télécharger SQL Server 2025, édition **Standard Developer**, depuis le site de Microsoft. Elle est gratuite pour le développement et les études. Si l'installateur propose une installation « De base », choisir **Personnalisée** : il faut pouvoir cocher les composants.
2. Dans le Centre d'installation, ouvrir **Installation**, puis **Nouvelle installation autonome SQL Server ou ajout de fonctionnalités à une installation existante**.
3. Page **Sélection de fonctionnalités**, cocher :
   - **Services Moteur de base de données** ;
   - **Analysis Services** ;
   - **Integration Services**, dans les fonctionnalités partagées.
4. Page **Configuration de l'instance** : garder l'**instance par défaut** (`MSSQLSERVER`). C'est le cas le plus simple, car toutes les commandes utilisent `localhost`.
5. Page **Configuration du moteur de base de données** : garder **Mode d'authentification Windows**, puis cliquer sur **Ajouter l'utilisateur actuel**. Le compte devient `sysadmin`.
6. Page **Configuration d'Analysis Services** :
   - choisir le mode **multidimensionnel** (*Multidimensional and Data Mining*) ;
   - cliquer sur **Ajouter l'utilisateur actuel**, sinon le déploiement du cube sera refusé.
7. Lancer l'installation et attendre la page **Terminé**.

> **Attention au mode d'Analysis Services.** Le mode par défaut de SQL Server 2025 est **tabulaire** ([documentation Microsoft](https://learn.microsoft.com/en-us/analysis-services/instances/install-windows/install-analysis-services?view=sql-analysis-services-2025)). Notre cube est multidimensionnel et ne s'y déploie pas. Le mode se choisit à l'installation : en cas d'erreur, désinstaller puis réinstaller Analysis Services.

**Vérifier**

```bat
sc query MSSQLSERVER
sc query MSSQLServerOLAPService
"%ProgramFiles%\Microsoft SQL Server\170\DTS\Binn\dtexec.exe" /?
```

Les deux premières commandes doivent afficher `RUNNING`. La troisième affiche la version de DTExec, qui doit commencer par `17.0`.

Pourquoi pas l'édition Express ? Elle ne contient pas Integration Services. Elle convient seulement à la variante T-SQL de la partie 6.1.

### 2.3 Pilote Microsoft OLE DB Driver 19

Il est installé avec SQL Server 2025. Vérifier d'abord :

```bat
powershell -NoProfile -Command "(New-Object System.Data.OleDb.OleDbEnumerator).GetElements() | Where-Object SOURCES_NAME -like 'MSOLEDBSQL*' | Select-Object SOURCES_NAME, SOURCES_DESCRIPTION"
```

La liste doit contenir `MSOLEDBSQL19`. S'il manque :

1. installer le **Microsoft Visual C++ Redistributable**, en version **x86 et x64** : l'installateur du pilote 64 bits exige les deux ;
2. installer **Microsoft OLE DB Driver 19 for SQL Server (x64)** depuis la [page de téléchargement](https://learn.microsoft.com/en-us/sql/connect/oledb/download-oledb-driver-for-sql-server?view=sql-server-ver17).

Pourquoi ce pilote précisément ? Les connexions des packages SSIS et la source de données du cube contiennent `Provider=MSOLEDBSQL19.1`.

### 2.4 sqlcmd

Ouvrir une **nouvelle** invite de commandes, puis :

```bat
where sqlcmd
sqlcmd -?
```

Si `sqlcmd` est introuvable, installer **Microsoft Command Line Utilities for SQL Server** ([téléchargement](https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-download-install?view=sql-server-ver17)), qui demande aussi le pilote Microsoft ODBC.

Prendre cette version dite « ODBC ». Il existe une autre version, écrite en Go et installée par `winget` : nous ne l'avons pas testée avec nos scripts.

### 2.5 SQL Server Management Studio 22

1. Télécharger et lancer `vs_SSMS.exe`. Il ouvre l'Installateur Visual Studio.
2. Onglet **Charges de travail** : cocher **Business Intelligence**, et vérifier que le composant **Analysis Services** est coché.
3. Cliquer sur **Installer**.

Ce composant est nécessaire : `run_cube_ssas.bat` utilise l'assistant de déploiement livré avec SSMS.

**Vérifier**

```bat
dir "%ProgramFiles%\Microsoft SQL Server Management Studio 22\Release\Common7\IDE\Microsoft.AnalysisServices.Deployment.exe"
```

Le fichier doit être trouvé. Le lanceur accepte aussi SSMS 21 et SSMS 20.

### 2.6 Visual Studio 2022 et ses extensions (facultatif)

Nécessaire seulement pour ouvrir les packages (partie 5) ou le projet du cube (partie 7.1).

1. Installer **Visual Studio Community 2022** avec la charge de travail **Stockage et traitement des données**.
2. Dans Visual Studio, ouvrir **Extensions → Gérer les extensions** et installer :
   - **SQL Server Integration Services Projects 2022+** : la version doit accepter la cible **SQL Server 2025**, ce qui est le cas de la version 2.2, publiée en avril 2026 ([annonce](https://techcommunity.microsoft.com/blog/ssis/sql-server-integration-services-projects-2022-ga/4507575)) ;
   - **Microsoft Analysis Services Projects 2022** : prendre la version la plus récente. La nôtre (17.0.39.18) compile le cube, mais ne sait pas le déployer sur l'édition Standard Developer.
3. Fermer Visual Studio pour laisser les extensions s'installer, puis le rouvrir.

**Vérifier**

```bat
"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -version "[17.0,18.0)" -property catalog_productDisplayVersion
```

La version doit commencer par `17.`. Les extensions apparaissent dans **Extensions → Gérer les extensions → Installées**.

### 2.7 Power BI Desktop (facultatif)

Installer depuis le Microsoft Store (sans droits administrateur) ou depuis le Centre de téléchargement Microsoft. Prendre la version 64 bits.

**Vérifier**, pour une installation depuis le Store :

```bat
powershell -NoProfile -Command "Get-AppxPackage *PowerBIDesktop* | Select-Object Name, Version"
```

Sinon, ouvrir Power BI Desktop, puis **Fichier → À propos de**.

### 2.8 Node.js (recommandé)

Il fait fonctionner l'application web (étape 5). Sans lui, la version HTML de secours s'ouvre à la place. Installer la version **LTS** depuis [nodejs.org](https://nodejs.org/), avec les options par défaut : `npm` est inclus.

**Vérifier**, dans une nouvelle invite de commandes :

```bat
node -v
npm -v
```

La version de Node.js doit être `v20.9` ou plus.

---

## 3. Préparation

### 3.1 Récupérer le projet

Le projet est remis dans une archive : `BI04-Transport-Urbain-Groupe4-UMMTO.zip`.

Clic droit sur l'archive → **Propriétés** → cocher **Débloquer** si la case existe → **OK**, puis clic droit → **Extraire tout**. Sans ce déblocage, Windows peut afficher un avertissement au lancement des `.bat`.

Le dossier peut être placé n'importe où, même si son chemin contient des espaces ou des accents. Il ne faut pas lancer les `.bat` depuis l'intérieur du zip.

### 3.2 Ouvrir une invite de commandes dans le dossier

Ouvrir le dossier du projet dans l'Explorateur, cliquer dans la barre d'adresse, taper `cmd`, puis **Entrée**. La commande suivante doit lister 6 fichiers :

```bat
dir /b *.bat
```

```
open_dashboard.bat
run_all_sql.bat
run_controls.bat
run_cube_ssas.bat
run_etl_ssis.bat
run_incremental.bat
```

### 3.3 Vérifier que le CSV est intact

```bat
certutil -hashfile data\raw\releves_ponctualite_externes.csv SHA256
```

Résultat attendu :

```
6b4ca1c278bb53686067b9ea8b8c11645f216e8d89965bd4f150042765d587e2
```

La taille attendue est de **5 959 octets**. Si elle vaut 5 858 octets, les fins de ligne ont été converties par Git (101 retours chariot en moins) : l'ETL refusera le fichier. Reprendre alors le CSV dans l'archive de l'équipe.

### 3.4 Vérifier le service, l'instance et les droits

```bat
sc query MSSQLSERVER
sqlcmd -S localhost -E -C -W -h -1 -Q "SET NOCOUNT ON; SELECT @@SERVERNAME; SELECT IS_SRVROLEMEMBER('sysadmin');"
```

- Le service doit être `RUNNING`. Sinon, dans une invite de commandes **administrateur** : `net start MSSQLSERVER`.
- La première valeur est le nom de l'instance.
- La seconde doit être `1` : le compte est `sysadmin`.

Pourquoi `sysadmin` ? `run_all_sql.bat` crée des bases, `run_cube_ssas.bat` crée une connexion pour le service Analysis Services, et la variante T-SQL utilise `BULK INSERT`.

Pour connaître toutes les instances du poste :

```bat
reg query "HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL"
```

---

## 4. Exécution avec les lanceurs .bat

Rester dans l'invite de commandes ouverte dans le dossier du projet. Les cinq étapes se lancent **dans l'ordre**.

Si `localhost` ne convient pas, ajouter le nom de l'instance après chaque commande (partie 6.2).

### Étape 1 : construire les 4 bases

**But.** Créer les bases, les tables, les procédures et les vues, puis alimenter l'OLTP simulé.

```bat
run_all_sql.bat
```

**Ce qui se passe.** Le lanceur trouve `sqlcmd`, teste la connexion, puis exécute `sql\00_run_all_sqlcmd.sql`. Les objets existants du projet sont supprimés et reconstruits. Aucune autre base du poste n'est touchée. Le chemin du dossier est enregistré dans `etl.Parametre` : SSIS s'en sert pour retrouver le CSV.

**Succès attendu**

```
=== Fin de la construction. Étape suivante : run_etl_ssis.bat --twice

[OK] Les 4 bases sont construites sur localhost.
```

**Vérifier**

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT COUNT(*) AS courses, SUM(CAST(ISNULL(nb_passagers, 0) AS INT)) AS passagers, SUM(CASE WHEN statut_execution = 'ANNULE' THEN 1 ELSE 0 END) AS annulees FROM BI04_Urbain_OLTP.oltp.Frequentation;"
```

```
courses|passagers|annulees
10860|882107|27
```

```bat
sqlcmd -S localhost -E -C -W -h -1 -Q "SET NOCOUNT ON; SELECT name FROM sys.databases WHERE LEFT(name, 11) = 'BI04_Urbain' ORDER BY name;"
```

```
BI04_Urbain_DWH
BI04_Urbain_ODS
BI04_Urbain_OLTP
BI04_Urbain_STG
```

**En cas d'échec**

| Message | Que faire |
|---|---|
| `sqlcmd est introuvable` | Refaire la partie 2.4, puis ouvrir une nouvelle invite de commandes |
| `Connexion impossible à l'instance` | Démarrer le service (partie 3.4), ou indiquer le nom de l'instance |
| `Msg 262` ou `Msg 916` | Compte sans droits : se connecter avec un compte `sysadmin` |
| Erreur `50001`, « Encodage incorrect » | Le script a été ouvert dans un mauvais encodage : le relancer par le `.bat` |

### Étape 2 : exécuter l'ETL deux fois

**But.** Charger l'entrepôt depuis les deux sources, puis prouver qu'une seconde exécution ne change rien.

```bat
run_etl_ssis.bat --twice
```

**Ce qui se passe.** `dtexec` exécute `Pkg_00_Master` deux fois. À chaque fois : sources → ODS, ODS → staging avec contrôle qualité, staging → entrepôt. Le lanceur utilise le projet compilé `ssis\deploy\BI04_Urbain_SSIS.ispac` et lui transmet l'instance et le chemin du CSV.

Par double-clic, l'option `--twice` n'est pas possible : lancer alors `run_etl_ssis.bat` deux fois.

**Succès attendu**

```
[OK] Chargement terminé : 2 lot(s) exécuté(s).
Étape suivante : run_controls.bat
```

**Vérifier les deux lots**

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT id_lot, statut, moteur, nb_lignes_source, nb_valides, nb_corrigees, nb_quarantaine, nb_rejetees, nb_chargees_fait FROM BI04_Urbain_STG.etl.ExecutionLog ORDER BY id_lot;"
```

```
id_lot|statut|moteur|nb_lignes_source|nb_valides|nb_corrigees|nb_quarantaine|nb_rejetees|nb_chargees_fait
1|SUCCES|SSIS|100|87|5|6|2|92
2|SUCCES|SSIS|100|87|5|6|2|92
```

**Vérifier que le second lot n'a rien modifié**

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT objet_cible, nb_lues, nb_inserees, nb_mises_a_jour FROM BI04_Urbain_STG.etl.StepLog WHERE id_lot = 2 AND etape IN ('Dimensions', 'Faits') ORDER BY id_etape;"
```

```
objet_cible|nb_lues|nb_inserees|nb_mises_a_jour
dw.DimLigne|12|0|0
dw.DimTrajet|60|0|0
dw.DimVehicule|66|0|0
dw.DimArret|8|0|0
dw.FaitFrequentation|10860|0|0
dw.FaitPonctualite|92|0|0
```

**En cas d'échec**

| Message | Que faire |
|---|---|
| `dtexec est introuvable` | Ajouter **Integration Services** avec l'installateur de SQL Server 2025, ou suivre la partie 6.1 |
| `bases non construites` | Relancer l'étape 1 |
| Version du package non prise en charge | Un `dtexec` antérieur à 17.0 a été trouvé : installer Integration Services 2025 |
| Fournisseur `MSOLEDBSQL19.1` non inscrit | Refaire la partie 2.3 |
| Erreur `50002` | CSV modifié ou mal encodé : refaire la partie 3.3 |
| Autre échec | Lire le journal des erreurs ci-dessous |

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT TOP (5) id_lot, procedure_nom, numero_erreur, message FROM BI04_Urbain_STG.etl.ErreurLog ORDER BY id_erreur DESC;"
```

Un avertissement sur les compteurs de performance est normal sans droits administrateur. Il n'a aucun effet sur les données.

### Étape 3 : lancer les requêtes et les 47 contrôles

**But.** Calculer les réponses aux 5 questions, les 4 KPI, puis vérifier automatiquement toute la chaîne.

```bat
run_controls.bat
```

**Ce qui se passe.** Le script `sql\06_run_after_ssis_sqlcmd.sql` affiche les requêtes Q1 à Q5, les KPI, le bilan des anomalies et le tableau des contrôles. Il s'arrête en erreur si un seul contrôle est KO.

**Succès attendu**, tout en bas :

```
nb_controles|nb_ok|nb_ko
47|47|0

Tous les contrôles sont OK.
=== Fin : solution BI 04 construite, chargée et contrôlée.

[OK] Tous les contrôles sont conformes : voir le tableau récapitulatif ci-dessus.
```

**Vérifier les KPI**

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT code_kpi, valeur, unite, statut FROM BI04_Urbain_DWH.bi.vw_KPI_Synthese ORDER BY code_kpi;"
```

```
code_kpi|valeur|unite|statut
KPI1|72.14|%|Conforme
KPI2|29.35|%|Hors cible
KPI3|9.92|min|Hors cible
KPI4|95.20|/100|Hors cible
```

« Hors cible » n'est pas une erreur : c'est le résultat de l'analyse.

**En cas d'échec** (erreur `50099`) : lire la colonne `resultat` et chercher `KO`. La cause la plus fréquente est un ETL lancé une seule fois : les contrôles D comparent deux lots. Si `run_incremental.bat` a déjà été lancé, l'entrepôt contient 102 relevés au lieu de 92 : revenir à l'état de référence (partie 8.4).

### Étape 4 : déployer le cube

**But.** Créer et traiter le cube qui alimente Power BI. Étape inutile si l'on s'arrête au tableau de bord web.

```bat
run_cube_ssas.bat
```

**Ce qui se passe.** Le lanceur donne au service Analysis Services la **lecture seule** de l'entrepôt (`sql\08_ssas_acces_lecture.sql`), puis déploie le cube avec l'assistant de SSMS et lance son traitement complet.

**Succès attendu**

```
[OK] Cube BI04_Transport_Urbain déployé et traité sur localhost (base BI04_Urbain_Cube).
```

La vérification par requête MDX est dans la partie 7.2.

**En cas d'échec**

| Message | Que faire |
|---|---|
| `Assistant de déploiement introuvable` | Ajouter le composant Analysis Services de SSMS (partie 2.5), ou déployer avec le script XMLA (partie 7.1) |
| Erreur `50040`, service Analysis Services introuvable | Installer Analysis Services (partie 2.2) |
| Échec du déploiement sur un serveur tabulaire | Réinstaller Analysis Services en mode multidimensionnel |
| Accès refusé pendant le déploiement | Le compte n'est pas administrateur d'Analysis Services : voir la partie 2.2, point 6 |

### Étape 5 : ouvrir le tableau de bord web

```bat
open_dashboard.bat
```

Le lanceur ouvre l'**application web** (`nextjs-dashboard\`) : page de présentation, tableau de bord et page d'exports, en français, anglais, arabe et kabyle. Elle demande Node.js (partie 2.8), mais pas SQL Server.

| Situation | Ce qui s'ouvre |
|---|---|
| Premier lancement, avec Internet | L'application web, après l'installation des dépendances et la compilation |
| Lancements suivants, avec ou sans Internet | L'application web, tout de suite |
| Node.js absent, ou l'application ne démarre pas | La **version HTML de secours**, `dashboard\index.html` |

Laisser ouverte la fenêtre du lanceur : la fermer arrête l'application.

**Vérifier.** La page de présentation doit afficher 72,14 %, 29,35 %, 9,92 min et 95,20. Le bouton « Accéder au Dashboard » ouvre les cinq vues, avec les mêmes valeurs.

**Avant une présentation**, lancer `open_dashboard.bat` une première fois, avec Internet, sur le PC qui servira. Le jour même, l'application démarre sans connexion.

**Ouvrir la version de secours.** Double-clic sur `dashboard\index.html`, ou :

```bat
open_dashboard.bat --html
```

Elle fonctionne sans Node.js, sans SQL Server et sans Internet, en français, avec les cinq mêmes vues.

Les deux versions montrent les données de l'exécution de référence : elles ne lisent pas les bases que vous venez de construire. Pour comparer, utiliser les requêtes de cette partie.

| Problème | Solution |
|---|---|
| La version HTML s'ouvre à la place de l'application | Lire le message de la fenêtre : installer Node.js (partie 2.8), ou relancer avec une connexion Internet |
| Le navigateur ne s'ouvre pas | Ouvrir l'adresse affichée dans la fenêtre, `http://localhost:3000` par défaut |
| Le port 3000 est déjà pris | Rien à faire : le lanceur prend le port libre suivant |

**État.** Application et script de démarrage testés sous Linux avec Node.js 22.22, dans Chromium 159 et Firefox 154. **À confirmer** sous Windows : `open_dashboard.bat` avec l'application web.

---

## 5. Exécution manuelle dans SSMS et Visual Studio

Cette partie remplace les étapes 1 à 3 de la partie 4. Elle sert à montrer le projet pendant la soutenance.

### 5.1 Construire les bases dans SSMS

1. Ouvrir SSMS. Type de serveur : **Moteur de base de données**. Nom du serveur : `localhost`. Authentification : **Windows**. Cocher **Approuver le certificat du serveur**, puis **Se connecter**.
2. **Fichier → Ouvrir → Fichier**, puis choisir `sql\00_run_all_sqlcmd.sql`.
3. Menu **Requête → Mode SQLCMD**. Les lignes qui commencent par `:` passent sur fond gris.
4. En haut du script, retirer les deux tirets devant `:setvar RootDir` et écrire le chemin du dossier entre guillemets :

   ```
   :setvar RootDir "C:\Projets\BI04-Transport-Urbain-Groupe4-UMMTO"
   ```

5. Appuyer sur **F5**. L'onglet **Messages** doit finir par `=== Fin de la construction`.
6. Fermer le fichier **sans l'enregistrer**. Une ligne `:setvar` restée active est prioritaire sur le chemin transmis par les lanceurs.
7. Dans l'Explorateur d'objets, clic droit sur **Bases de données → Actualiser** : les 4 bases `BI04_Urbain_*` apparaissent.

### 5.2 Exécuter l'ETL dans Visual Studio

1. Double-cliquer sur `ssis\BI04_Urbain_SSIS.sln`.
2. Dans l'**Explorateur de solutions**, vérifier la présence des 5 packages, de `Pkg_00_Master` à `Pkg_04_Incremental`.
3. Il n'y a rien à configurer. La tâche `PRC - Detecter Serveur SQL` garde l'instance du paramètre `ServeurSQL` si les 4 bases y sont accessibles, sinon elle cherche une instance locale. `PRC - Detecter Chemin CSV` fait de même pour le fichier. Les deux ont été testées sous Windows.
4. Clic droit sur **Pkg_00_Master.dtsx → Exécuter le package**.
5. Attendre que toutes les tâches portent une coche verte, y compris les trois tâches `EPT` qui appellent `Pkg_01`, `Pkg_02` et `Pkg_03`.
6. Menu **Déboguer → Arrêter le débogage**.
7. Recommencer les points 4 à 6 une seconde fois.

Un seul cas particulier : `SCR - Résoudre chemin CSV` peut devenir rouge alors que le package continue. Ce n'est pas bloquant : la recherche de secours prend le relais.

Pour imposer une instance, double-cliquer sur **Project.params** et modifier la valeur de `ServeurSQL`.

**Valider les packages sans les exécuter (facultatif).** Faire d'abord **Générer → Régénérer la solution**, puis, dans l'invite de commandes ouverte dans le dossier du projet :

```bat
for %P in (Pkg_00_Master Pkg_01_OLTP_CSV_to_ODS Pkg_02_ODS_to_STG Pkg_03_STG_to_DWH Pkg_04_Incremental) do dtexec /Validate /Project "ssis\BI04_Urbain_SSIS\bin\Development\BI04_Urbain_SSIS.ispac" /Package "%P.dtsx"
```

### 5.3 Lancer les contrôles dans SSMS

1. Ouvrir `sql\06_run_after_ssis_sqlcmd.sql`.
2. Activer le **Mode SQLCMD** et renseigner `RootDir`, comme en 5.1.
3. **F5**. Dans l'onglet **Résultats**, la dernière grille affiche `nb_controles = 47`, `nb_ok = 47`, `nb_ko = 0`.
4. Fermer sans enregistrer.

---

## 6. Variantes : T-SQL sans SSIS, instance nommée

### 6.1 Sans Integration Services

La version T-SQL applique les mêmes règles que les packages. Elle sert de secours et de point de comparaison.

1. Construire les bases : `run_all_sql.bat`.
2. Exécuter **deux fois** la commande suivante, depuis le dossier du projet :

   ```bat
   sqlcmd -S localhost -E -C -f 65001 -b -v RootDir="%CD%" -i sql\07_run_reference_tsql_sqlcmd.sql
   ```

   Succès attendu : `=== Lot T-SQL de référence terminé.`
3. Lancer `run_controls.bat`.

Dans `etl.ExecutionLog`, la colonne `moteur` vaut alors `T-SQL` au lieu de `SSIS`. Les sommes de contrôle de `etl.EtatLot` sont identiques à celles de SSIS sur les 8 objets comparés.

Le fichier CSV est lu par `BULK INSERT` : il doit être accessible depuis la machine qui héberge SQL Server.

Avec SQL Server **Express**, cette variante est la seule possible. Le cube et Power BI ne sont pas disponibles ; le tableau de bord web fonctionne.

### 6.2 Instance nommée

Ajouter le nom de l'instance à chaque lanceur. Exemple avec une instance `BI2025` :

```bat
run_all_sql.bat .\BI2025
run_etl_ssis.bat .\BI2025 --twice
run_controls.bat .\BI2025
run_cube_ssas.bat .\BI2025
```

Remplacer aussi `localhost` par `.\BI2025` dans les requêtes de vérification.

- Les services s'appellent alors `MSSQL$BI2025` et `MSOLAP$BI2025`.
- `run_cube_ssas.bat` utilise le **même nom** pour le moteur SQL et pour Analysis Services : les deux doivent être installés dans la même instance.
- Dans Visual Studio, l'instance est détectée automatiquement. On peut aussi l'écrire dans **Project.params**, paramètre `ServeurSQL`.

---

## 7. Cube SSAS, puis Power BI

### 7.1 Déployer le cube à la main

Choisir **une** des deux méthodes. `run_cube_ssas.bat` fait la même chose en une commande.

**Avec SSMS**

1. Se connecter au **moteur de base de données**, ouvrir `sql\08_ssas_acces_lecture.sql`, puis **F5**. Le résultat affiche le compte du service Analysis Services et le rôle `db_datareader`.
2. Dans l'Explorateur d'objets : **Connecter → Analysis Services**, serveur `localhost`.
3. **Fichier → Ouvrir → Fichier**, choisir `ssas\deploy\BI04_Urbain_Cube.xmla`, puis **F5**.
4. Clic droit sur **Bases de données → Actualiser** : `BI04_Urbain_Cube` apparaît.

**Avec Visual Studio 2022**

1. Exécuter `sql\08_ssas_acces_lecture.sql` dans SSMS, comme ci-dessus.
2. Ouvrir `ssas\BI04_Urbain_Cube.sln`.
3. Clic droit sur le projet → **Propriétés → Déploiement** : *Serveur* doit valoir `localhost`.
4. Clic droit sur le projet → **Déployer**. Le traitement complet suit automatiquement.

Si le déploiement échoue avec « The current edition 'StandardDeveloper64' … is not supported by the client », l'extension Analysis Services est trop ancienne. La mettre à jour, ou utiliser SSMS.

### 7.2 Vérifier le cube par une requête MDX

Dans SSMS, connexion Analysis Services : clic droit sur `BI04_Urbain_Cube` → **Nouvelle requête → MDX**.

```
SELECT { [Measures].[Taux Occupation %],
         [Measures].[Taux Ponctualite 5 min %],
         [Measures].[Retard Moyen Declare min],
         [Measures].[Indice Priorite Ajustement],
         [Measures].[Correlation Occupation Retard] } ON COLUMNS
FROM [BI04_Transport_Urbain];
```

Résultat attendu : **72,14**, **29,35**, **9,92**, **95,20** et **0,0241**.

Classement des lignes :

```
SELECT { [Measures].[Indice Priorite Ajustement] } ON COLUMNS,
       ORDER([Lignes du reseau], [Measures].[Indice Priorite Ajustement], BDESC) ON ROWS
FROM [BI04_Transport_Urbain];
```

Les quatre premières lignes doivent être LIG-011 (95,20), LIG-012 (79,69), LIG-002 (66,95) et LIG-001 (66,76).

### 7.3 Connecter Power BI Desktop

> **État : à confirmer.** Le cube et ses valeurs sont vérifiés par requêtes MDX. La connexion en direct depuis Power BI Desktop n'a pas encore été confirmée.

1. **Accueil → Obtenir les données → Base de données → Base de données SQL Server Analysis Services**.
2. Serveur : `localhost`. Choisir **Connexion en direct** (*Connect live*), puis **OK**.
3. Sélectionner le cube `BI04_Transport_Urbain`, puis **OK**.

Pourquoi en direct ? Power BI réutilise les KPI définis dans le cube, sans copier les données ni réécrire les formules. En contrepartie, on ne peut pas créer de mesure dans le rapport : seules celles du cube sont disponibles ([limites documentées](https://learn.microsoft.com/en-us/power-bi/connect-data/desktop-ssas-multidimensional)).

Dans le volet **Données** :

- les mesures de fréquentation sont dans la table `Fait Frequentation`, celles de ponctualité dans `Fait Ponctualite` ;
- `Indice Priorite Ajustement` et `Correlation Occupation Retard` ne dépendent d'aucun groupe de mesures : les chercher dans la table `Measures`.

### 7.4 Construire le rapport, visuel par visuel

**Visuel 1 : quatre cartes KPI.** Une carte par mesure.

| Carte | Valeur attendue |
|---|---:|
| `Taux Occupation %` | 72,14 |
| `Taux Ponctualite 5 min %` | 29,35 |
| `Retard Moyen Declare min` | 9,92 |
| `Indice Priorite Ajustement` | 95,20 |

**Visuel 2 : courbe mensuelle (question 1).** Axe X : dimension Date, hiérarchie Calendrier, niveau Mois. Axe Y : `nb_passagers`.

| Janvier | Février | Mars | Avril | Mai | Juin |
|---:|---:|---:|---:|---:|---:|
| 146 905 | 142 963 | 152 436 | 153 135 | 158 215 | 128 453 |

**Visuel 3 : barres horizontales (question 2).** Axe Y : `Code ligne`. Axe X : `Taux Occupation %`. Ajouter deux lignes constantes, à 60 et à 85 : ce sont les bornes de la cible.

| Ligne | Occupation (%) | Ligne | Occupation (%) |
|---|---:|---|---:|
| LIG-011 | 81,34 | LIG-010 | 71,99 |
| LIG-002 | 80,21 | LIG-007 | 71,73 |
| LIG-001 | 77,37 | LIG-003 | 66,08 |
| LIG-006 | 75,51 | LIG-008 | 62,65 |
| LIG-004 | 74,84 | LIG-009 | 60,42 |
| LIG-012 | 73,12 | LIG-005 | 59,53 |

**Visuel 4 : histogramme groupé (question 3).** Axe X : `Tranche`. Axe Y : `Retard Moyen Declare min` et `Ecart Horaire Moyen HR-HP min`.

| Tranche | Retard déclaré (min) | Écart horaire (min) |
|---|---:|---:|
| Pointe matin (06:00-08:59) | 9,56 | 10,00 |
| Matinée (09:00-11:59) | 9,78 | 10,00 |
| Mi-journée (12:00-15:59) | 9,52 | 10,00 |
| Pointe soir (16:00-18:59) | 11,00 | 10,00 |

**Visuel 5 : nuage de points (question 4).** Axe X : `Taux Occupation %`. Axe Y : `Retard Moyen Declare min`. Détails : `Code trajet` et `Jour`. On doit obtenir **92 points**, sans tendance visible. Ajouter une carte `Correlation Occupation Retard` : **0,0241**.

**Visuel 6 : tableau classé (question 5).** Colonnes : `Code ligne` et `Indice Priorite Ajustement`, tri décroissant.

| Rang | Ligne | Indice | Rang | Ligne | Indice |
|---:|---|---:|---:|---|---:|
| 1 | LIG-011 | 95,20 | 7 | LIG-007 | 46,61 |
| 2 | LIG-012 | 79,69 | 8 | LIG-006 | 44,43 |
| 3 | LIG-002 | 66,95 | 9 | LIG-003 | 37,68 |
| 4 | LIG-001 | 66,76 | 10 | LIG-009 | 34,17 |
| 5 | LIG-010 | 53,98 | 11 | LIG-008 | 33,56 |
| 6 | LIG-004 | 52,93 | 12 | LIG-005 | 22,72 |

Au-dessus du niveau ligne (catégorie, réseau, total), `Indice Priorite Ajustement` renvoie l'indice le plus élevé des lignes concernées, pas une moyenne.

**Test de filtre.** Ajouter un segment `Type de jour` et choisir **Ouvrable** : l'occupation du réseau passe à **82,73 %** et celle de LIG-011 à **93,23 %**.

---

## 8. Chargement incrémental facultatif

À lancer **en dernier**, après la fiche de validation : cette démonstration modifie l'entrepôt.

### 8.1 But

Montrer qu'un second fichier peut être chargé sans tout recharger : seuls les relevés nouveaux ou modifiés sont traités. Le fichier `data\incremental\releves_ponctualite_externes_lot2.csv` contient 15 relevés **simulés par l'équipe**. Le fichier du prestataire n'est ni lu ni modifié.

### 8.2 Lancer

```bat
run_incremental.bat
```

Sans Integration Services : `run_incremental.bat --tsql`.

**Ce qui se passe.** Le lanceur installe les procédures de `sql\03_stg\04_incremental.sql`, exécute `Pkg_04_Incremental` deux fois sur le même fichier, puis lance 11 contrôles. `Pkg_04_Incremental` et `run_incremental.bat` ont été testés sous Windows.

**Succès attendu** : `nb_controles = 11`, `nb_ok = 11`, `nb_ko = 0`, puis :

```
[OK] Chargement incrémental exécuté, rejoué et contrôlé : voir les tableaux ci-dessus.
```

Dans Visual Studio : exécuter d'abord `sql\03_stg\04_incremental.sql` dans SSMS, puis clic droit sur `Pkg_04_Incremental.dtsx` → **Exécuter le package**. Le paramètre `CheminIncrement` peut rester vide.

### 8.3 Vérifier

Si l'ETL complet a été exécuté exactement deux fois, le premier lot incrémental porte le numéro 3 :

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT type_delta, resultat, COUNT(*) AS nb FROM BI04_Urbain_STG.etl.DeltaReleve WHERE id_lot = 3 GROUP BY type_delta, resultat ORDER BY type_delta, resultat;"
```

```
type_delta|resultat|nb
INCHANGE|IGNORE|2
MODIFIE|MIS_A_JOUR|1
MODIFIE|QUARANTAINE|1
NOUVEAU|INSERE|10
NOUVEAU|REJETE|1
```

| Indicateur | Avant | Après |
|---|---:|---:|
| Relevés dans `dw.FaitPonctualite` | 92 | 102 |
| Retard moyen déclaré | 9,92 min | 9,64 min |
| Ponctualité à 5 min | 29,35 % | 30,39 % |

Le cube garde ses anciennes valeurs tant qu'il n'est pas retraité avec `run_cube_ssas.bat`.

### 8.4 Revenir à l'état de référence

```bat
run_all_sql.bat
run_etl_ssis.bat --twice
run_controls.bat
```

C'est obligatoire avant de relancer `run_controls.bat`, qui attend 92 relevés. Relancer aussi `run_cube_ssas.bat` si le cube a été retraité entre-temps.

---

## 9. Fiche de validation

À remplir **avant** le chargement incrémental. Chaque valeur est affichée par la commande indiquée.

| ✔ | Contrôle | Valeur attendue | Où la lire |
|:---:|---|---|---|
| ☐ | Empreinte SHA-256 du CSV | `6b4ca1c2…65d587e2` | Partie 3.3 |
| ☐ | Bases construites | 4 | Étape 1 |
| ☐ | Courses dans l'OLTP | **10 860** | Étape 1 |
| ☐ | Passagers | **882 107** | Étape 1 |
| ☐ | Lots ETL réussis | 2, statut `SUCCES` | Étape 2 |
| ☐ | Balance des relevés | **87 + 5 + 6 + 2 = 100** | Étape 2 |
| ☐ | Relevés chargés dans le fait | **92** | Étape 2 |
| ☐ | Second lot : insertions et mises à jour | 0 et 0 | Étape 2 |
| ☐ | Contrôles automatiques | **47 OK sur 47** | Étape 3 |
| ☐ | KPI 1, taux d'occupation | **72,14 %** | Étape 3 |
| ☐ | KPI 2, ponctualité à 5 min | **29,35 %** | Étape 3 |
| ☐ | KPI 3, retard moyen déclaré | **9,92 min** | Étape 3 |
| ☐ | KPI 4, indice de priorité maximal | **95,20** (LIG-011) | Étape 3 |
| ☐ | Cube : mêmes KPI par MDX | 72,14 ; 29,35 ; 9,92 ; 95,20 | Partie 7.2 |
| ☐ | Application web ouverte (à confirmer sous Windows) | mêmes KPI | Étape 5 |
| ☐ | Version HTML de secours ouverte | mêmes KPI | Étape 5 |
| ☐ | Power BI connecté au cube (à confirmer) | mêmes KPI | Partie 7.4 |

| | |
|---|---|
| Date et nom du testeur | ........................................ |
| Version de Windows | ........................................ |
| Version de SQL Server (`SELECT @@VERSION;`) | ........................................ |
| Nom de l'instance | ........................................ |
| Remarques | ........................................ |

---

## 10. Dépannage, remise à zéro, désinstallation et glossaire

### 10.1 Dépannage par étape

Les erreurs propres à chaque lanceur sont traitées dans la partie 4. Voici les autres cas.

| Étape | Symptôme | Cause | Solution |
|---|---|---|---|
| Installation | Le pilote OLE DB refuse de s'installer | Un des deux Visual C++ Redistributable manque | Installer x86 **et** x64 |
| Lanceurs | Windows affiche « Windows a protégé votre ordinateur » | Fichier venant d'Internet | Débloquer le zip (partie 3.1), ou **Informations complémentaires → Exécuter quand même** |
| Lanceurs | `n'est pas reconnu` sous PowerShell | Mauvaise console | Utiliser `cmd` |
| SSMS | `:setvar` ou `:r` en erreur | Mode SQLCMD inactif | **Requête → Mode SQLCMD** |
| SSMS | Variable `RootDir` non définie | Ligne `:setvar` en commentaire | La décommenter et renseigner le chemin |
| SSMS | `:r` : fichier introuvable | Chemin de `RootDir` faux | Écrire le chemin du dossier, sans `\` final |
| SSIS | `PRC - Detecter Serveur SQL` échoue | Aucune instance locale 2016 ou plus joignable | Démarrer le service, ou renseigner `ServeurSQL` |
| SSIS | `PRC - Detecter Chemin CSV` échoue | CSV absent ou trop profond dans les dossiers | Relancer `run_all_sql.bat`, ou définir la variable `BI04_ROOT` avec le chemin du dossier |
| SSIS | Erreur `50001` pendant l'ETL | OLTP et ODS différents | Relancer `run_all_sql.bat`, puis l'ETL |
| SSIS | Erreur `50003` | Staging incomplet | Lire `etl.StepLog`, puis relancer l'ETL |
| SSIS | Erreur `50010` | La somme des décisions ne vaut pas le nombre de relevés | Relancer l'ETL ; si l'erreur persiste, reconstruire |
| SSIS | Erreur `50030` | Package enfant lancé avec un `IdLot` différent de 0 | Laisser `IdLot = 0` |
| Contrôles | Erreur `50099` | Un contrôle est KO | Voir l'étape 3 |
| Cube | Échec d'ouverture de session de `NT Service\MSSQLServerOLAPService` | Le service n'a pas accès à l'entrepôt | Exécuter `sql\08_ssas_acces_lecture.sql` |
| Power BI | Anciennes valeurs | Cube non retraité | `run_cube_ssas.bat`, puis **Actualiser** |
| Incrémental | Erreur `50051` | Chargement complet absent | `run_etl_ssis.bat --twice` d'abord |
| Incrémental | Erreur `50052` | Fichier vide | Reprendre le fichier d'origine |
| Incrémental | Erreur `50053` | Dossier du projet inconnu | Relancer `run_all_sql.bat`, ou renseigner `CheminIncrement` |
| Incrémental | Erreur `50098` | Contrôle KO, souvent parce que la démonstration a déjà été lancée | Revenir à l'état de référence (partie 8.4) |

Pour savoir où l'ETL s'est arrêté :

```bat
sqlcmd -S localhost -E -C -W -s "|" -Q "SELECT TOP (10) id_lot, etape, objet_cible, nb_lues, nb_inserees, message FROM BI04_Urbain_STG.etl.StepLog ORDER BY id_etape DESC;"
```

### 10.2 Remise à zéro

`run_all_sql.bat` suffit : il vide et reconstruit les 4 bases, y compris l'historique de l'ODS et les journaux. Relancer ensuite les étapes 2 à 4.

### 10.3 Désinstallation propre

> Ces commandes suppriment définitivement les bases et le cube du projet. Fermer d'abord SSMS, Visual Studio et Power BI.

1. **Cube.** Dans SSMS, connexion Analysis Services : clic droit sur `BI04_Urbain_Cube` → **Supprimer**.
2. **Bases.**

   ```bat
   sqlcmd -S localhost -E -C -b -Q "DROP DATABASE IF EXISTS BI04_Urbain_DWH, BI04_Urbain_STG, BI04_Urbain_ODS, BI04_Urbain_OLTP;"
   ```

3. **Connexion du service Analysis Services**, seulement si aucun autre projet ne l'utilise :

   ```bat
   sqlcmd -S localhost -E -C -b -Q "DROP LOGIN [NT Service\MSSQLServerOLAPService];"
   ```

4. **Variable `BI04_ROOT`**, seulement si vous l'avez créée : **Paramètres → Système → Informations système → Paramètres avancés du système → Variables d'environnement**.
5. **Dossier du projet** : le supprimer dans l'Explorateur.
6. **Logiciels**, si plus rien ne les utilise : **Paramètres → Applications → Applications installées**, chercher « SQL Server », puis **Désinstaller**. Faire de même pour SSMS, Visual Studio, Power BI Desktop et Node.js.

### 10.4 Glossaire

| Terme | Définition | Dans ce projet |
|---|---|---|
| **OLTP** | Base de gestion quotidienne, organisée pour enregistrer des opérations | `BI04_Urbain_OLTP`, 7 tables |
| **ODS** (*Operational Data Store*) | Copie fidèle et historisée des sources, sans correction | `BI04_Urbain_ODS` : une image complète par lot |
| **Staging** | Zone de préparation, vidée à chaque chargement | `BI04_Urbain_STG`, schéma `stg` |
| **ETL** | Extraire, transformer, charger | Les packages SSIS `Pkg_00` à `Pkg_04` |
| **Lot** | Une exécution complète de l'ETL, avec un numéro | `etl.ExecutionLog.id_lot` |
| **Grain** | Ce que représente une ligne d'une table de faits | 1 trajet × 1 date ; 1 relevé |
| **Fait, mesure** | Événement analysé, et valeur numérique que l'on agrège | Course et passagers ; relevé et retard |
| **Dimension conforme** | Dimension partagée par plusieurs faits, avec les mêmes clés et définitions | Date, Ligne, Trajet, Tranche horaire |
| **Constellation** | Plusieurs tables de faits qui partagent des dimensions | 2 faits, 6 dimensions |
| **Clé de substitution** | Numéro interne à l'entrepôt, indépendant du code métier | Colonnes `sk_…` ; code métier : `bk_…` |
| **SCD1** (*Slowly Changing Dimension*, type 1) | La nouvelle valeur d'un attribut remplace l'ancienne, sans historique | Lignes, trajets, véhicules, arrêts |
| **MERGE** | Instruction SQL qui insère les lignes nouvelles et met à jour celles qui ont changé | Chargement des 2 faits |
| **Drill-across** | Agréger chaque fait séparément, puis rapprocher les résultats par les dimensions communes | Question 4 : occupation et retard |
| **Quarantaine** | Donnée douteuse mise de côté en attendant une décision | 6 relevés dans `stg.RejetQuarantaine` |
| **Cube** | Base multidimensionnelle dont les agrégats et les indicateurs sont calculés côté serveur | `BI04_Transport_Urbain` |
| **MDX** | Langage de requête des cubes | Les 4 KPI et la corrélation |
| **P90** (90e centile) | Valeur sous laquelle se trouvent 90 % des observations | Retard P90 : 18 min |
