/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027
   4ème année ingénieur en informatique, spécialité intelligence artificielle
   Groupe 4 : Ait Chaouche Lyes, Boudjabout Yacine, Harrouche Samy, Irnatene Nabil
   -----------------------------------------------------------------------------
   Fichier : sql/00_setup/00_create_database_and_schemas.sql
   Rôle    : création (si absentes) des 4 bases de la solution et de leurs schémas.
     BI04_Urbain_OLTP   oltp       source opérationnelle simulée (source 1)
     BI04_Urbain_ODS    ods        Operational Data Store : copie fidèle, typée et
                                   historisée par lot de l'OLTP et du fichier externe
     BI04_Urbain_STG    stg, etl   staging area transitoire : contrôle qualité,
                                   quarantaine et rejets ; journaux et procédures ETL
     BI04_Urbain_DWH    dw, bi     entrepôt en constellation et vues de restitution
   Flux    : OLTP + fichier CSV -> ODS -> STG -> DWH (packages SSIS du dossier ssis).
   Les 4 bases sont sur la même instance : les références inter-bases utilisent
   des noms en trois parties (base.schéma.objet).
   Cible   : SQL Server 2019 / 2022 / 2025 (testé sur 2025 - 17.0.1165.4)
   ============================================================================= */
USE [master];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

/* Même classement pour les 4 bases : aucune conversion dans les jointures inter-bases */
IF DB_ID(N'BI04_Urbain_OLTP') IS NULL
BEGIN
    CREATE DATABASE [BI04_Urbain_OLTP] COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT N'Base BI04_Urbain_OLTP créée.';
END
ELSE
    PRINT N'Base BI04_Urbain_OLTP déjà présente : conservée.';
GO
ALTER DATABASE [BI04_Urbain_OLTP] SET RECOVERY SIMPLE;
GO

IF DB_ID(N'BI04_Urbain_ODS') IS NULL
BEGIN
    CREATE DATABASE [BI04_Urbain_ODS] COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT N'Base BI04_Urbain_ODS créée.';
END
ELSE
    PRINT N'Base BI04_Urbain_ODS déjà présente : conservée.';
GO
ALTER DATABASE [BI04_Urbain_ODS] SET RECOVERY SIMPLE;
GO

IF DB_ID(N'BI04_Urbain_STG') IS NULL
BEGIN
    CREATE DATABASE [BI04_Urbain_STG] COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT N'Base BI04_Urbain_STG créée.';
END
ELSE
    PRINT N'Base BI04_Urbain_STG déjà présente : conservée.';
GO
ALTER DATABASE [BI04_Urbain_STG] SET RECOVERY SIMPLE;
GO

IF DB_ID(N'BI04_Urbain_DWH') IS NULL
BEGIN
    CREATE DATABASE [BI04_Urbain_DWH] COLLATE SQL_Latin1_General_CP1_CI_AS;
    PRINT N'Base BI04_Urbain_DWH créée.';
END
ELSE
    PRINT N'Base BI04_Urbain_DWH déjà présente : conservée.';
GO
ALTER DATABASE [BI04_Urbain_DWH] SET RECOVERY SIMPLE;
GO

/* ---------------------------------------------------------- Schémas par base */
USE [BI04_Urbain_OLTP];
GO
IF SCHEMA_ID(N'oltp') IS NULL EXEC (N'CREATE SCHEMA oltp AUTHORIZATION dbo;');   -- système opérationnel simulé
GO

USE [BI04_Urbain_ODS];
GO
IF SCHEMA_ID(N'ods') IS NULL EXEC (N'CREATE SCHEMA ods AUTHORIZATION dbo;');   -- copie consolidée et historisée des sources
GO

USE [BI04_Urbain_STG];
GO
IF SCHEMA_ID(N'stg') IS NULL EXEC (N'CREATE SCHEMA stg AUTHORIZATION dbo;');   -- données transitoires en préparation
IF SCHEMA_ID(N'etl') IS NULL EXEC (N'CREATE SCHEMA etl AUTHORIZATION dbo;');   -- procédures et journaux ETL
GO

USE [BI04_Urbain_DWH];
GO
IF SCHEMA_ID(N'dw') IS NULL EXEC (N'CREATE SCHEMA dw AUTHORIZATION dbo;');   -- entrepôt (constellation)
IF SCHEMA_ID(N'bi') IS NULL EXEC (N'CREATE SCHEMA bi AUTHORIZATION dbo;');   -- vues de restitution
GO

SELECT 1 AS ordre, N'BI04_Urbain_OLTP' AS base, s.name AS schema_cree
FROM BI04_Urbain_OLTP.sys.schemas AS s WHERE s.name IN (N'oltp')
UNION ALL
SELECT 2 AS ordre, N'BI04_Urbain_ODS' AS base, s.name AS schema_cree
FROM BI04_Urbain_ODS.sys.schemas AS s WHERE s.name IN (N'ods')
UNION ALL
SELECT 3 AS ordre, N'BI04_Urbain_STG' AS base, s.name AS schema_cree
FROM BI04_Urbain_STG.sys.schemas AS s WHERE s.name IN (N'stg', N'etl')
UNION ALL
SELECT 4 AS ordre, N'BI04_Urbain_DWH' AS base, s.name AS schema_cree
FROM BI04_Urbain_DWH.sys.schemas AS s WHERE s.name IN (N'dw', N'bi')
ORDER BY ordre, schema_cree;
GO
