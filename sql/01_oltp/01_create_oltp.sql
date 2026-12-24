/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/01_oltp/01_create_oltp.sql
   Base    : BI04_Urbain_OLTP
   Rôle    : DDL du système opérationnel simulé (schéma oltp), modèle 3NF.
   Règles de gestion implémentées (voir rapport, partie 2) :
     RG01 Une ligne est identifiée par un code LIG-nnn ; son nom est unique.
     RG02 Un arrêt est identifié par un code ARR-nnn ; son nom est unique ;
          un arrêt peut être desservi par plusieurs lignes.
     RG03 Un véhicule appartient à un seul type ; la capacité est portée
          par le type (pas de dépendance transitive dans Vehicule).
     RG04 Un trajet (service planifié récurrent) appartient à une seule ligne ;
          convention de codification : TRJ-n -> LIG-((n - 1) mod 12 + 1).
     RG05 Un trajet a un véhicule titulaire ; un véhicule est titulaire
          d'au plus un trajet.
     RG06 Un trajet dessert une séquence ordonnée d'arrêts (HorairePlanifie) ;
          un arrêt n'apparaît qu'une fois par trajet.
     RG07 Chaque trajet possède exactement un point de contrôle de ponctualité.
     RG08 Une exécution (Frequentation) concerne un trajet à une date ;
          au plus une exécution par couple (trajet, date).
     RG09 Une exécution est REALISE ou ANNULE ; annulée => ni passagers,
          ni véhicule réel, motif obligatoire.
     RG10 Une exécution réalisée est assurée par un véhicule réel (titulaire
          ou véhicule de réserve) ; nb_passagers >= 0.
     RG11 La période d'exploitation couverte va du 01/01/2026 au 30/06/2026.
     RG12 Aucune donnée de ponctualité (heure réelle, retard) n'est stockée
          dans l'OLTP : elle provient exclusivement du fichier externe.
   ============================================================================= */
USE [BI04_Urbain_OLTP];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

/* ---------------------------------------------------------------- LIGNE (RG01) */
CREATE TABLE oltp.Ligne
(
    code_ligne          CHAR(7)       NOT NULL,
    nom_ligne           NVARCHAR(80)  NOT NULL,
    categorie_ligne     NVARCHAR(30)  NOT NULL,
    longueur_km         DECIMAL(5,2)  NOT NULL,
    date_mise_service   DATE          NOT NULL,
    est_active          BIT           NOT NULL CONSTRAINT DF_Ligne_active DEFAULT (1),
    CONSTRAINT PK_Ligne PRIMARY KEY CLUSTERED (code_ligne),
    CONSTRAINT UK_Ligne_nom UNIQUE (nom_ligne),
    CONSTRAINT CK_Ligne_code CHECK (code_ligne LIKE 'LIG-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Ligne_categorie CHECK (categorie_ligne IN (N'Structurante', N'Principale', N'Desserte')),
    CONSTRAINT CK_Ligne_longueur CHECK (longueur_km > 0 AND longueur_km <= 60)
);
GO

/* ----------------------------------------------------------------- ARRET (RG02) */
CREATE TABLE oltp.Arret
(
    code_arret          CHAR(7)       NOT NULL,
    nom_arret           NVARCHAR(60)  NOT NULL,
    zone_tarifaire      NVARCHAR(30)  NOT NULL,
    type_arret          NVARCHAR(30)  NOT NULL,
    CONSTRAINT PK_Arret PRIMARY KEY CLUSTERED (code_arret),
    CONSTRAINT UK_Arret_nom UNIQUE (nom_arret),
    CONSTRAINT CK_Arret_code CHECK (code_arret LIKE 'ARR-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Arret_type CHECK (type_arret IN (N'Pôle d''échanges', N'Arrêt principal', N'Terminus'))
);
GO

/* ---------------------------------------------------------- TYPE VEHICULE (RG03) */
CREATE TABLE oltp.TypeVehicule
(
    code_type           VARCHAR(5)    NOT NULL,
    libelle_type        NVARCHAR(40)  NOT NULL,
    capacite_totale     SMALLINT      NOT NULL,
    places_assises      SMALLINT      NOT NULL,
    CONSTRAINT PK_TypeVehicule PRIMARY KEY CLUSTERED (code_type),
    CONSTRAINT UK_TypeVehicule_libelle UNIQUE (libelle_type),
    CONSTRAINT CK_TypeVehicule_capacite CHECK (capacite_totale BETWEEN 20 AND 250),
    CONSTRAINT CK_TypeVehicule_assises CHECK (places_assises > 0 AND places_assises <= capacite_totale)
);
GO

/* --------------------------------------------------------------- VEHICULE (RG03) */
CREATE TABLE oltp.Vehicule
(
    code_vehicule       CHAR(7)       NOT NULL,
    code_type           VARCHAR(5)    NOT NULL,
    energie             NVARCHAR(20)  NOT NULL,
    annee_mise_service  SMALLINT      NOT NULL,
    statut_parc         NVARCHAR(20)  NOT NULL,
    CONSTRAINT PK_Vehicule PRIMARY KEY CLUSTERED (code_vehicule),
    CONSTRAINT FK_Vehicule_Type FOREIGN KEY (code_type) REFERENCES oltp.TypeVehicule (code_type),
    CONSTRAINT CK_Vehicule_code CHECK (code_vehicule LIKE 'VEH-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Vehicule_energie CHECK (energie IN (N'Diesel', N'GNC', N'Électrique')),
    CONSTRAINT CK_Vehicule_annee CHECK (annee_mise_service BETWEEN 2005 AND 2026),
    CONSTRAINT CK_Vehicule_statut CHECK (statut_parc IN (N'Titulaire', N'Réserve'))
);
GO
CREATE NONCLUSTERED INDEX IX_Vehicule_type ON oltp.Vehicule (code_type);
GO

/* ------------------------------------------------------------ TRAJET (RG04-RG05) */
CREATE TABLE oltp.Trajet
(
    code_trajet             CHAR(7)   NOT NULL,
    code_ligne              CHAR(7)   NOT NULL,
    rang_service            TINYINT   NOT NULL,
    heure_depart            TIME(0)   NOT NULL,
    code_vehicule_titulaire CHAR(7)   NOT NULL,
    est_actif               BIT       NOT NULL CONSTRAINT DF_Trajet_actif DEFAULT (1),
    CONSTRAINT PK_Trajet PRIMARY KEY CLUSTERED (code_trajet),
    CONSTRAINT FK_Trajet_Ligne FOREIGN KEY (code_ligne) REFERENCES oltp.Ligne (code_ligne),
    CONSTRAINT FK_Trajet_Vehicule FOREIGN KEY (code_vehicule_titulaire) REFERENCES oltp.Vehicule (code_vehicule),
    CONSTRAINT UK_Trajet_ligne_rang UNIQUE (code_ligne, rang_service),
    CONSTRAINT UK_Trajet_vehicule UNIQUE (code_vehicule_titulaire),
    CONSTRAINT CK_Trajet_code CHECK (code_trajet LIKE 'TRJ-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Trajet_rang CHECK (rang_service BETWEEN 1 AND 20),
    /* RG04 : convention de rapprochement TRJ-n -> LIG-((n - 1) mod 12 + 1) */
    CONSTRAINT CK_Trajet_convention_ligne CHECK
        (CAST(SUBSTRING(code_ligne, 5, 3) AS INT) = (CAST(SUBSTRING(code_trajet, 5, 3) AS INT) - 1) % 12 + 1)
);
GO
CREATE NONCLUSTERED INDEX IX_Trajet_ligne ON oltp.Trajet (code_ligne);
GO

/* ---------------------------------------------------- HORAIRE PLANIFIE (RG06-RG07) */
CREATE TABLE oltp.HorairePlanifie
(
    id_horaire          INT IDENTITY(1,1) NOT NULL,
    code_trajet         CHAR(7)   NOT NULL,
    code_arret          CHAR(7)   NOT NULL,
    ordre_passage       TINYINT   NOT NULL,
    heure_prevue        TIME(0)   NOT NULL,
    est_point_controle  BIT       NOT NULL CONSTRAINT DF_Horaire_controle DEFAULT (0),
    CONSTRAINT PK_HorairePlanifie PRIMARY KEY CLUSTERED (id_horaire),
    CONSTRAINT FK_Horaire_Trajet FOREIGN KEY (code_trajet) REFERENCES oltp.Trajet (code_trajet),
    CONSTRAINT FK_Horaire_Arret FOREIGN KEY (code_arret) REFERENCES oltp.Arret (code_arret),
    CONSTRAINT UK_Horaire_trajet_ordre UNIQUE (code_trajet, ordre_passage),
    CONSTRAINT UK_Horaire_trajet_arret UNIQUE (code_trajet, code_arret),
    CONSTRAINT CK_Horaire_ordre CHECK (ordre_passage BETWEEN 1 AND 30)
);
GO
/* RG07 : un seul point de contrôle par trajet (index unique filtré) */
CREATE UNIQUE NONCLUSTERED INDEX UX_Horaire_point_controle
    ON oltp.HorairePlanifie (code_trajet) WHERE est_point_controle = 1;
GO
CREATE NONCLUSTERED INDEX IX_Horaire_arret ON oltp.HorairePlanifie (code_arret);
GO

/* -------------------------------------------------------- FREQUENTATION (RG08-RG11) */
CREATE TABLE oltp.Frequentation
(
    id_frequentation    INT IDENTITY(1,1) NOT NULL,
    code_trajet         CHAR(7)       NOT NULL,
    date_execution      DATE          NOT NULL,
    statut_execution    VARCHAR(8)    NOT NULL,
    code_vehicule_reel  CHAR(7)       NULL,
    nb_passagers        SMALLINT      NULL,
    motif_annulation    NVARCHAR(60)  NULL,
    CONSTRAINT PK_Frequentation PRIMARY KEY CLUSTERED (id_frequentation),
    CONSTRAINT FK_Frequentation_Trajet FOREIGN KEY (code_trajet) REFERENCES oltp.Trajet (code_trajet),
    CONSTRAINT FK_Frequentation_Vehicule FOREIGN KEY (code_vehicule_reel) REFERENCES oltp.Vehicule (code_vehicule),
    CONSTRAINT UK_Frequentation_trajet_date UNIQUE (code_trajet, date_execution),
    CONSTRAINT CK_Frequentation_periode CHECK (date_execution BETWEEN '20260101' AND '20260630'),
    CONSTRAINT CK_Frequentation_statut CHECK (statut_execution IN ('REALISE', 'ANNULE')),
    CONSTRAINT CK_Frequentation_passagers CHECK (nb_passagers IS NULL OR nb_passagers >= 0),
    CONSTRAINT CK_Frequentation_coherence CHECK
    (
        (statut_execution = 'REALISE' AND nb_passagers IS NOT NULL AND code_vehicule_reel IS NOT NULL AND motif_annulation IS NULL)
     OR (statut_execution = 'ANNULE'  AND nb_passagers IS NULL     AND code_vehicule_reel IS NULL     AND motif_annulation IS NOT NULL)
    )
);
GO
CREATE NONCLUSTERED INDEX IX_Frequentation_date ON oltp.Frequentation (date_execution) INCLUDE (code_trajet, statut_execution, nb_passagers);
CREATE NONCLUSTERED INDEX IX_Frequentation_vehicule ON oltp.Frequentation (code_vehicule_reel);
GO

SELECT t.name AS table_oltp, COUNT(c.column_id) AS nb_colonnes
FROM sys.tables AS t
JOIN sys.columns AS c ON c.object_id = t.object_id
WHERE SCHEMA_NAME(t.schema_id) = N'oltp'
GROUP BY t.name
ORDER BY t.name;
GO
