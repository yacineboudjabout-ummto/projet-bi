/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027
   4ème année ingénieur en informatique, spécialité intelligence artificielle
   Groupe 4 : Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil
   -----------------------------------------------------------------------------
   Fichier : sql/06_run_after_ssis_sqlcmd.sql  -  RESULTATS ET CONTROLES
   À lancer après deux exécutions de Pkg_00_Master.dtsx : requêtes analytiques
   Q1 à Q5, KPI, puis contrôles automatiques des 4 bases et bilan.
   -----------------------------------------------------------------------------
   Le dossier du projet est transmis par la variable RootDir : aucun chemin n'est
   écrit dans ce script. Lancement habituel : double-clic sur run_controls.bat.
   Dans les lignes :r, les guillemets commencent après la variable : sqlcmd et SSMS
   ne remplacent pas une variable placée entre guillemets.
   ============================================================================= */
-- Pour exécution manuelle dans SSMS (Mode SQLCMD) uniquement : décommenter et renseigner le chemin local
-- :setvar RootDir "<dossier du projet>"
:on error exit

PRINT N'=== 05 - Requêtes analytiques Q1 à Q5';
GO
:r $(RootDir)"\sql\05_analytics\01_analytical_queries.sql"
PRINT N'=== 05 - KPI';
GO
:r $(RootDir)"\sql\05_analytics\02_kpis.sql"
PRINT N'=== 06 - Contrôles, bilan, reproductibilité et séparation des 4 bases';
GO
:r $(RootDir)"\sql\06_controles\01_controles_qualite_et_bilan.sql"

PRINT N'=== Fin : solution BI 04 construite, chargée et contrôlée.';
GO
