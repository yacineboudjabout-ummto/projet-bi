/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027
   4ème année ingénieur en informatique, spécialité intelligence artificielle
   Groupe 4 : Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil
   -----------------------------------------------------------------------------
   Fichier : sql/00_run_all_sqlcmd.sql  -  CONSTRUCTION
   Construit les 4 bases (OLTP, ODS, STG, DWH), alimente l'OLTP et les dimensions
   statiques, crée les procédures ETL et les vues. Étapes suivantes :
     1. run_etl_ssis.bat --twice   (ou Pkg_00_Master.dtsx deux fois dans Visual Studio)
     2. run_controls.bat
     3. dashboard\index.html
   Le script est rejouable : 01_drop_objects_safe.sql nettoie les schémas du
   projet avant reconstruction complète.
   -----------------------------------------------------------------------------
   Le dossier du projet est transmis par la variable RootDir : aucun chemin n'est
   écrit dans ce script. Lancement habituel : double-clic sur run_all_sql.bat.
   Dans les lignes :r, les guillemets commencent après la variable : sqlcmd et SSMS
   ne remplacent pas une variable placée entre guillemets.
   ============================================================================= */
-- Pour exécution manuelle dans SSMS (Mode SQLCMD) uniquement : décommenter et renseigner le chemin local
-- :setvar RootDir "<dossier du projet>"
:on error exit

PRINT N'=== 00 - Bases OLTP, ODS, STG, DWH et schémas';
GO
:r $(RootDir)"\sql\00_setup\00_create_database_and_schemas.sql"
PRINT N'=== 00 - Nettoyage sûr';
GO
:r $(RootDir)"\sql\00_setup\01_drop_objects_safe.sql"
PRINT N'=== 01 - BI04_Urbain_OLTP : DDL';
GO
:r $(RootDir)"\sql\01_oltp\01_create_oltp.sql"
PRINT N'=== 01 - BI04_Urbain_OLTP : alimentation (seed fixe)';
GO
:r $(RootDir)"\sql\01_oltp\02_seed_oltp.sql"
PRINT N'=== 02 - BI04_Urbain_ODS : tables historisées par lot';
GO
:r $(RootDir)"\sql\02_ods\01_create_ods.sql"
PRINT N'=== 03 - BI04_Urbain_STG : staging et journaux';
GO
:r $(RootDir)"\sql\03_stg\01_create_staging_and_logs.sql"
PRINT N'=== 03 - BI04_Urbain_STG : procédures ETL';
GO
:r $(RootDir)"\sql\03_stg\02_etl_procedures.sql"
PRINT N'=== 03 - BI04_Urbain_STG : version T-SQL de référence';
GO
:r $(RootDir)"\sql\03_stg\03_reference_tsql.sql"
PRINT N'=== 04 - BI04_Urbain_DWH : DDL';
GO
:r $(RootDir)"\sql\04_dw\01_create_dw.sql"
PRINT N'=== 04 - BI04_Urbain_DWH : dimensions statiques';
GO
:r $(RootDir)"\sql\04_dw\02_populate_static_dims.sql"
PRINT N'=== 05 - BI04_Urbain_DWH : vues bi';
GO
:r $(RootDir)"\sql\05_analytics\03_bi_views.sql"

/* Dossier du projet : utilisé par SSIS pour retrouver le CSV quand le package est lancé
   depuis Visual Studio, dont le répertoire courant n'est pas celui du projet */
SET QUOTED_IDENTIFIER OFF;   -- le chemin est entre guillemets : une apostrophe y est permise
GO
INSERT INTO BI04_Urbain_STG.etl.Parametre (cle, valeur) VALUES ('RootDir', "$(RootDir)");
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT N'=== Fin de la construction. Étape suivante : run_etl_ssis.bat --twice';
GO
