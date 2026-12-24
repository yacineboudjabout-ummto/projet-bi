/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/02_ods/01_create_ods.sql
   Base    : BI04_Urbain_ODS
   Rôle    : Operational Data Store (ODS), couche persistante placée entre les
             sources et la staging area.
     ods.<7 tables OLTP>      image fidèle et typée de BI04_Urbain_OLTP à chaque lot
     ods.PonctualiteExterne   image brute du fichier du prestataire à chaque lot
                              (texte, aucune transformation, aucune correction)
     ods.LotExtraction        lots d'extraction complets : définit le lot courant
     ods.vw_Courses_Consolidees, ods.vw_PonctualiteExterne_Courante
                              requêtage opérationnel sur le dernier lot complet
   Historisation : chaque lot AJOUTE une image complète, identifiée par id_lot et
   estampillée (source_systeme, nom_fichier_source, date_extraction). Rien n'est
   vidé ni corrigé ici : le nettoyage et les rejets relèvent de BI04_Urbain_STG.
   ============================================================================= */
USE [BI04_Urbain_ODS];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

CREATE TABLE ods.LotExtraction
(
    id_lot          INT            NOT NULL,        -- numéro de lot de BI04_Urbain_STG.etl.ExecutionLog
    date_fin        DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Lot_date DEFAULT (SYSDATETIME()),
    nb_lignes_oltp  INT            NOT NULL,
    nb_lignes_csv   INT            NOT NULL,
    CONSTRAINT PK_ods_LotExtraction PRIMARY KEY CLUSTERED (id_lot)
);
GO

/* =================================== IMAGE HISTORISEE DES 7 TABLES DE L'OLTP */
CREATE TABLE ods.Ligne
(
    id_lot              INT            NOT NULL,
    code_ligne          CHAR(7)        NOT NULL,
    nom_ligne           NVARCHAR(80)   NOT NULL,
    categorie_ligne     NVARCHAR(30)   NOT NULL,
    longueur_km         DECIMAL(5,2)   NOT NULL,
    date_mise_service   DATE           NOT NULL,
    est_active          BIT            NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_Ligne_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_Ligne_fic DEFAULT (N'table oltp.Ligne'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Ligne_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_Ligne PRIMARY KEY CLUSTERED (id_lot, code_ligne)
);
GO

CREATE TABLE ods.Arret
(
    id_lot              INT            NOT NULL,
    code_arret          CHAR(7)        NOT NULL,
    nom_arret           NVARCHAR(60)   NOT NULL,
    zone_tarifaire      NVARCHAR(30)   NOT NULL,
    type_arret          NVARCHAR(30)   NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_Arret_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_Arret_fic DEFAULT (N'table oltp.Arret'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Arret_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_Arret PRIMARY KEY CLUSTERED (id_lot, code_arret)
);
GO

CREATE TABLE ods.TypeVehicule
(
    id_lot              INT            NOT NULL,
    code_type           VARCHAR(5)     NOT NULL,
    libelle_type        NVARCHAR(40)   NOT NULL,
    capacite_totale     SMALLINT       NOT NULL,
    places_assises      SMALLINT       NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_TypeVehicule_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_TypeVehicule_fic DEFAULT (N'table oltp.TypeVehicule'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_TypeVehicule_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_TypeVehicule PRIMARY KEY CLUSTERED (id_lot, code_type)
);
GO

CREATE TABLE ods.Vehicule
(
    id_lot              INT            NOT NULL,
    code_vehicule       CHAR(7)        NOT NULL,
    code_type           VARCHAR(5)     NOT NULL,
    energie             NVARCHAR(20)   NOT NULL,
    annee_mise_service  SMALLINT       NOT NULL,
    statut_parc         NVARCHAR(20)   NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_Vehicule_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_Vehicule_fic DEFAULT (N'table oltp.Vehicule'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Vehicule_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_Vehicule PRIMARY KEY CLUSTERED (id_lot, code_vehicule)
);
GO

CREATE TABLE ods.Trajet
(
    id_lot              INT            NOT NULL,
    code_trajet             CHAR(7)    NOT NULL,
    code_ligne              CHAR(7)    NOT NULL,
    rang_service            TINYINT    NOT NULL,
    heure_depart            TIME(0)    NOT NULL,
    code_vehicule_titulaire CHAR(7)    NOT NULL,
    est_actif               BIT        NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_Trajet_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_Trajet_fic DEFAULT (N'table oltp.Trajet'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Trajet_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_Trajet PRIMARY KEY CLUSTERED (id_lot, code_trajet)
);
GO

CREATE TABLE ods.HorairePlanifie
(
    id_lot              INT            NOT NULL,
    id_horaire          INT            NOT NULL,
    code_trajet         CHAR(7)        NOT NULL,
    code_arret          CHAR(7)        NOT NULL,
    ordre_passage       TINYINT        NOT NULL,
    heure_prevue        TIME(0)        NOT NULL,
    est_point_controle  BIT            NOT NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_HorairePlanifie_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_HorairePlanifie_fic DEFAULT (N'table oltp.HorairePlanifie'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_HorairePlanifie_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_HorairePlanifie PRIMARY KEY CLUSTERED (id_lot, id_horaire)
);
GO

CREATE TABLE ods.Frequentation
(
    id_lot              INT            NOT NULL,
    id_frequentation    INT            NOT NULL,
    code_trajet         CHAR(7)        NOT NULL,
    date_execution      DATE           NOT NULL,
    statut_execution    VARCHAR(8)     NOT NULL,
    code_vehicule_reel  CHAR(7)        NULL,
    nb_passagers        SMALLINT       NULL,
    motif_annulation    NVARCHAR(60)   NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_Frequentation_src DEFAULT (N'BI04_Urbain_OLTP'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_Frequentation_fic DEFAULT (N'table oltp.Frequentation'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_Frequentation_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_Frequentation PRIMARY KEY CLUSTERED (id_lot, id_frequentation),
    CONSTRAINT UK_ods_Frequentation UNIQUE (id_lot, code_trajet, date_execution)
);
GO

/* ====================================== IMAGE BRUTE DU FICHIER EXTERNE */
CREATE TABLE ods.PonctualiteExterne
(
    id_extraction       BIGINT IDENTITY(1,1) NOT NULL,   -- ordre d'insertion = ordre du fichier
    id_lot              INT            NOT NULL CONSTRAINT DF_ods_Ponct_lot DEFAULT (0),   -- 0 : import en cours
    num_ligne_csv       SMALLINT       NULL,             -- n° de ligne physique (en-tête = 1), affecté en fin d'extraction
    Ref_Releve          NVARCHAR(100)  NULL,
    Ref_Trajet          NVARCHAR(100)  NULL,
    Code_Ligne          NVARCHAR(100)  NULL,
    Date_Releve         NVARCHAR(100)  NULL,
    Arret               NVARCHAR(100)  NULL,
    Heure_Prevue        NVARCHAR(100)  NULL,
    Heure_Reelle        NVARCHAR(100)  NULL,
    Retard_Minutes      NVARCHAR(100)  NULL,
    source_systeme      NVARCHAR(60)   NOT NULL CONSTRAINT DF_ods_PonctualiteExterne_src DEFAULT (N'Prestataire externe'),
    nom_fichier_source  NVARCHAR(260)  NOT NULL CONSTRAINT DF_ods_PonctualiteExterne_fic DEFAULT (N'releves_ponctualite_externes.csv'),
    date_extraction     DATETIME2(3)   NOT NULL CONSTRAINT DF_ods_PonctualiteExterne_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ods_PonctualiteExterne PRIMARY KEY CLUSTERED (id_extraction)
);
GO
CREATE UNIQUE NONCLUSTERED INDEX UX_ods_Ponctualite_lot_ligne
    ON ods.PonctualiteExterne (id_lot, num_ligne_csv) WHERE num_ligne_csv IS NOT NULL;
GO

/* Point d'entrée de BULK INSERT pour la version T-SQL de référence (8 colonnes du fichier) */
CREATE OR ALTER VIEW ods.vw_Import_CSV
AS
SELECT Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes
FROM ods.PonctualiteExterne;
GO

/* ================================= REQUETAGE OPERATIONNEL (DERNIER LOT COMPLET) */
CREATE OR ALTER VIEW ods.vw_PonctualiteExterne_Courante
AS
SELECT p.id_lot, p.num_ligne_csv, p.Ref_Releve, p.Ref_Trajet, p.Code_Ligne, p.Date_Releve, p.Arret,
       p.Heure_Prevue, p.Heure_Reelle, p.Retard_Minutes, p.source_systeme, p.nom_fichier_source, p.date_extraction
FROM ods.PonctualiteExterne AS p
WHERE p.id_lot = (SELECT MAX(l.id_lot) FROM ods.LotExtraction AS l);
GO

CREATE OR ALTER VIEW ods.vw_Courses_Consolidees
AS
SELECT f.id_lot, f.id_frequentation, f.date_execution, f.code_trajet, t.code_ligne, l.nom_ligne, l.categorie_ligne,
       f.statut_execution, f.code_vehicule_reel, tv.libelle_type, tv.capacite_totale, f.nb_passagers, f.motif_annulation,
       f.date_extraction
FROM ods.Frequentation AS f
JOIN ods.Trajet AS t ON t.id_lot = f.id_lot AND t.code_trajet = f.code_trajet
JOIN ods.Ligne  AS l ON l.id_lot = f.id_lot AND l.code_ligne  = t.code_ligne
LEFT JOIN ods.Vehicule     AS v  ON v.id_lot  = f.id_lot AND v.code_vehicule = f.code_vehicule_reel
LEFT JOIN ods.TypeVehicule AS tv ON tv.id_lot = f.id_lot AND tv.code_type    = v.code_type
WHERE f.id_lot = (SELECT MAX(x.id_lot) FROM ods.LotExtraction AS x);
GO

SELECT t.name AS table_ods FROM sys.tables AS t WHERE SCHEMA_NAME(t.schema_id) = N'ods' ORDER BY t.name;
GO
