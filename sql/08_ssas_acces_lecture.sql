/* =============================================================================
   Projet BI 04 - Analyse des performances d'un réseau de transport urbain
   UMMTO - FGEI - Département d'Informatique - 2026/2027 - Groupe 4
   -----------------------------------------------------------------------------
   Fichier : sql/08_ssas_acces_lecture.sql
   Rôle    : autorise le service Analysis Services de la même instance à LIRE
             BI04_Urbain_DWH, et rien d'autre (rôle db_datareader). C'est nécessaire
             pour traiter le cube : la source de données utilise le compte du
             service (ImpersonateServiceAccount), sans mot de passe.
   À lancer une fois, après sql/00_run_all_sqlcmd.sql.
   Annuler : DROP USER dans BI04_Urbain_DWH, puis DROP LOGIN du même nom.
   ============================================================================= */
USE [BI04_Urbain_DWH];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO
/* Instance par défaut : MSSQLServerOLAPService ; instance nommée : MSOLAP$<instance> */
DECLARE @compte SYSNAME = N'NT Service\' + CASE WHEN SERVERPROPERTY('InstanceName') IS NULL THEN N'MSSQLServerOLAPService'
                                               ELSE N'MSOLAP$' + CAST(SERVERPROPERTY('InstanceName') AS SYSNAME) END;
DECLARE @sql NVARCHAR(MAX);

IF SUSER_SID(@compte) IS NULL
    THROW 50040, N'Service Analysis Services introuvable sur cette machine : installer SSAS en mode multidimensionnel.', 1;

IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE sid = SUSER_SID(@compte))
BEGIN
    SET @sql = N'CREATE LOGIN ' + QUOTENAME(@compte) + N' FROM WINDOWS;';
    EXEC sys.sp_executesql @sql;
END;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE sid = SUSER_SID(@compte))
BEGIN
    SET @sql = N'CREATE USER ' + QUOTENAME(@compte) + N' FOR LOGIN ' + QUOTENAME(@compte) + N';';
    EXEC sys.sp_executesql @sql;
END;
SET @sql = N'ALTER ROLE db_datareader ADD MEMBER ' + QUOTENAME(@compte) + N';';
EXEC sys.sp_executesql @sql;

SELECT p.name AS compte, r.name AS role_base
FROM sys.database_role_members AS m
JOIN sys.database_principals AS p ON p.principal_id = m.member_principal_id
JOIN sys.database_principals AS r ON r.principal_id = m.role_principal_id
WHERE p.sid = SUSER_SID(@compte);
GO
