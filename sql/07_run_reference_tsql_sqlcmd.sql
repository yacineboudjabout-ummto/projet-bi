/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027
   4ème année ingénieur en informatique, spécialité intelligence artificielle
   Groupe 4 : Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil
   -----------------------------------------------------------------------------
   Fichier : sql/07_run_reference_tsql_sqlcmd.sql  -  VERSION T-SQL DE REFERENCE
   Exécute un lot complet OLTP + CSV -> ODS -> STG -> DWH sans SSIS, avec les mêmes
   règles. Après un lot SSIS, les contrôles de run_controls.bat comparent les deux
   lots : des sommes de contrôle identiques prouvent l'équivalence des deux versions.
   Le fichier CSV doit être accessible depuis la machine qui héberge SQL Server.
   Lancement, depuis le dossier du projet :
     sqlcmd -S localhost -E -C -f 65001 -b -v RootDir="%CD%" -i sql\07_run_reference_tsql_sqlcmd.sql
   ============================================================================= */
-- Pour exécution manuelle dans SSMS (Mode SQLCMD) uniquement : décommenter et renseigner le chemin local
-- :setvar RootDir "<dossier du projet>"
:on error exit
USE [BI04_Urbain_STG];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

SET QUOTED_IDENTIFIER OFF;   -- le chemin est entre guillemets : une apostrophe y est permise
GO
EXEC etl.usp_Ref_Executer_Pipeline @chemin_csv = "$(RootDir)\data\raw\releves_ponctualite_externes.csv";
GO
PRINT N'=== Lot T-SQL de référence terminé.';
GO
