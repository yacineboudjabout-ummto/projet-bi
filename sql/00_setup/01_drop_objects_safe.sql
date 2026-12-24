/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/00_setup/01_drop_objects_safe.sql
   Rôle    : nettoyage sûr avant reconstruction complète.
             Supprime uniquement les objets des schémas du projet :
               BI04_Urbain_DWH (dw, bi), BI04_Urbain_STG (stg, etl),
               BI04_Urbain_ODS (ods), BI04_Urbain_OLTP (oltp),
             dans l'ordre des dépendances :
             1) vues, procédures, fonctions ; 2) contraintes FOREIGN KEY ; 3) tables.
             Les bases elles-mêmes sont conservées ; aucune autre base de
             l'instance n'est touchée. L'historique de l'ODS n'est effacé que par ce
             script : les packages ETL ne vident jamais l'ODS.
             Les schémas stg et etl que l'ODS contenait dans une version antérieure
             du projet sont aussi nettoyés.
   ============================================================================= */

/* ================================================================= BI04_Urbain_DWH */
USE [BI04_Urbain_DWH];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

DECLARE @sql NVARCHAR(MAX) = N'';

/* 1) Vues, procédures stockées, fonctions */
SELECT @sql = @sql
    + N'DROP '
    + CASE o.type WHEN 'V' THEN N'VIEW' WHEN 'P' THEN N'PROCEDURE' ELSE N'FUNCTION' END
    + N' ' + QUOTENAME(s.name) + N'.' + QUOTENAME(o.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'dw', N'bi')
  AND o.type IN ('V', 'P', 'FN', 'IF', 'TF')
ORDER BY CASE o.type WHEN 'V' THEN 1 WHEN 'P' THEN 2 ELSE 3 END, o.name;

/* 2) Contraintes de clé étrangère */
SELECT @sql = @sql
    + N'ALTER TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name)
    + N' DROP CONSTRAINT ' + QUOTENAME(fk.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.foreign_keys AS fk
JOIN sys.tables  AS t ON t.object_id = fk.parent_object_id
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'dw', N'bi');

/* 3) Tables */
SELECT @sql = @sql
    + N'DROP TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.tables  AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'dw', N'bi');

IF LEN(@sql) > 0
BEGIN
    EXEC sys.sp_executesql @sql;
    PRINT N'BI04_Urbain_DWH : objets existants supprimés.';
END
ELSE
    PRINT N'BI04_Urbain_DWH : aucun objet à supprimer (première exécution).';
GO

SELECT N'BI04_Urbain_DWH' AS base, COUNT(*) AS objets_restants
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'dw', N'bi')
  AND o.is_ms_shipped = 0
  AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF');
GO

/* ================================================================= BI04_Urbain_STG */
USE [BI04_Urbain_STG];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

DECLARE @sql NVARCHAR(MAX) = N'';

/* 1) Vues, procédures stockées, fonctions */
SELECT @sql = @sql
    + N'DROP '
    + CASE o.type WHEN 'V' THEN N'VIEW' WHEN 'P' THEN N'PROCEDURE' ELSE N'FUNCTION' END
    + N' ' + QUOTENAME(s.name) + N'.' + QUOTENAME(o.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'stg', N'etl')
  AND o.type IN ('V', 'P', 'FN', 'IF', 'TF')
ORDER BY CASE o.type WHEN 'V' THEN 1 WHEN 'P' THEN 2 ELSE 3 END, o.name;

/* 2) Contraintes de clé étrangère */
SELECT @sql = @sql
    + N'ALTER TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name)
    + N' DROP CONSTRAINT ' + QUOTENAME(fk.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.foreign_keys AS fk
JOIN sys.tables  AS t ON t.object_id = fk.parent_object_id
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'stg', N'etl');

/* 3) Tables */
SELECT @sql = @sql
    + N'DROP TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.tables  AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'stg', N'etl');

IF LEN(@sql) > 0
BEGIN
    EXEC sys.sp_executesql @sql;
    PRINT N'BI04_Urbain_STG : objets existants supprimés.';
END
ELSE
    PRINT N'BI04_Urbain_STG : aucun objet à supprimer (première exécution).';
GO

SELECT N'BI04_Urbain_STG' AS base, COUNT(*) AS objets_restants
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'stg', N'etl')
  AND o.is_ms_shipped = 0
  AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF');
GO

/* ================================================================= BI04_Urbain_ODS */
USE [BI04_Urbain_ODS];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

DECLARE @sql NVARCHAR(MAX) = N'';

/* 1) Vues, procédures stockées, fonctions */
SELECT @sql = @sql
    + N'DROP '
    + CASE o.type WHEN 'V' THEN N'VIEW' WHEN 'P' THEN N'PROCEDURE' ELSE N'FUNCTION' END
    + N' ' + QUOTENAME(s.name) + N'.' + QUOTENAME(o.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'ods', N'stg', N'etl')
  AND o.type IN ('V', 'P', 'FN', 'IF', 'TF')
ORDER BY CASE o.type WHEN 'V' THEN 1 WHEN 'P' THEN 2 ELSE 3 END, o.name;

/* 2) Contraintes de clé étrangère */
SELECT @sql = @sql
    + N'ALTER TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name)
    + N' DROP CONSTRAINT ' + QUOTENAME(fk.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.foreign_keys AS fk
JOIN sys.tables  AS t ON t.object_id = fk.parent_object_id
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'ods', N'stg', N'etl');

/* 3) Tables */
SELECT @sql = @sql
    + N'DROP TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.tables  AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'ods', N'stg', N'etl');

IF LEN(@sql) > 0
BEGIN
    EXEC sys.sp_executesql @sql;
    PRINT N'BI04_Urbain_ODS : objets existants supprimés.';
END
ELSE
    PRINT N'BI04_Urbain_ODS : aucun objet à supprimer (première exécution).';
GO

SELECT N'BI04_Urbain_ODS' AS base, COUNT(*) AS objets_restants
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'ods', N'stg', N'etl')
  AND o.is_ms_shipped = 0
  AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF');
GO
IF SCHEMA_ID(N'stg') IS NOT NULL EXEC (N'DROP SCHEMA stg;');
IF SCHEMA_ID(N'etl') IS NOT NULL EXEC (N'DROP SCHEMA etl;');
GO

/* ================================================================= BI04_Urbain_OLTP */
USE [BI04_Urbain_OLTP];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

DECLARE @sql NVARCHAR(MAX) = N'';

/* 1) Vues, procédures stockées, fonctions */
SELECT @sql = @sql
    + N'DROP '
    + CASE o.type WHEN 'V' THEN N'VIEW' WHEN 'P' THEN N'PROCEDURE' ELSE N'FUNCTION' END
    + N' ' + QUOTENAME(s.name) + N'.' + QUOTENAME(o.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'oltp')
  AND o.type IN ('V', 'P', 'FN', 'IF', 'TF')
ORDER BY CASE o.type WHEN 'V' THEN 1 WHEN 'P' THEN 2 ELSE 3 END, o.name;

/* 2) Contraintes de clé étrangère */
SELECT @sql = @sql
    + N'ALTER TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name)
    + N' DROP CONSTRAINT ' + QUOTENAME(fk.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.foreign_keys AS fk
JOIN sys.tables  AS t ON t.object_id = fk.parent_object_id
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'oltp');

/* 3) Tables */
SELECT @sql = @sql
    + N'DROP TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N';' + NCHAR(13) + NCHAR(10)
FROM sys.tables  AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN (N'oltp');

IF LEN(@sql) > 0
BEGIN
    EXEC sys.sp_executesql @sql;
    PRINT N'BI04_Urbain_OLTP : objets existants supprimés.';
END
ELSE
    PRINT N'BI04_Urbain_OLTP : aucun objet à supprimer (première exécution).';
GO

SELECT N'BI04_Urbain_OLTP' AS base, COUNT(*) AS objets_restants
FROM sys.objects AS o
JOIN sys.schemas AS s ON s.schema_id = o.schema_id
WHERE s.name IN (N'oltp')
  AND o.is_ms_shipped = 0
  AND o.type IN ('U', 'V', 'P', 'FN', 'IF', 'TF');
GO
