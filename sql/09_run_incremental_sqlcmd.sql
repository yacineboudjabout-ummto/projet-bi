/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027
   Groupe 4 : Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil
   -----------------------------------------------------------------------------
   Fichier : sql/09_run_incremental_sqlcmd.sql  -  INCREMENTAL, VERSION T-SQL
   Équivalent de Pkg_04_Incremental.dtsx, pour un poste sans Integration Services.
   Charge un second fichier du prestataire, puis le rejoue pour prouver que la
   seconde exécution ne modifie rien. À lancer après run_controls.bat : la
   démonstration porte dw.FaitPonctualite de 92 à 102 relevés.
   Le fichier data/raw/releves_ponctualite_externes.csv n'est ni lu ni modifié.
   Retour à l'état de référence : run_all_sql.bat puis run_etl_ssis.bat --twice.
   Le fichier CSV doit être accessible depuis la machine qui héberge SQL Server.
   Lancement habituel : run_incremental.bat --tsql.
   ============================================================================= */
-- Pour exécution manuelle dans SSMS (Mode SQLCMD) uniquement : décommenter et renseigner le chemin local
-- :setvar RootDir "<dossier du projet>"
:on error exit

PRINT N'=== Installation de la procédure incrémentale';
GO
:r $(RootDir)"\sql\03_stg\04_incremental.sql"

PRINT N'=== Lot incrémental 1 : chargement du second fichier';
GO
SET QUOTED_IDENTIFIER OFF;   -- le chemin est entre guillemets : une apostrophe y est permise
GO
EXEC BI04_Urbain_STG.etl.usp_Ref_Executer_Increment @chemin_csv = "$(RootDir)\data\incremental\releves_ponctualite_externes_lot2.csv";
GO

PRINT N'=== Lot incrémental 2 : rejeu du même fichier (rien ne doit changer)';
GO
EXEC BI04_Urbain_STG.etl.usp_Ref_Executer_Increment @chemin_csv = "$(RootDir)\data\incremental\releves_ponctualite_externes_lot2.csv";
GO
SET QUOTED_IDENTIFIER ON;
GO

:r $(RootDir)"\sql\06_controles\02_controles_incremental.sql"
PRINT N'=== Fin du chargement incrémental.';
GO
