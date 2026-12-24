/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/04_dw/01_create_dw.sql
   Base    : BI04_Urbain_DWH
   Rôle    : DDL de l'entrepôt (schéma dw) - modèle en constellation.
     2 tables de faits :
       dw.FaitFrequentation  grain = 1 trajet x 1 date (x ligne, véhicule réel, tranche)
       dw.FaitPonctualite    grain = 1 relevé valide ou corrigé
                             (x arrêt, trajet, ligne, date, tranche)
     4 dimensions conformes (partagées) : DimDate, DimLigne, DimTrajet, DimTrancheHoraire
     2 dimensions spécifiques           : DimVehicule (fréquentation), DimArret (ponctualité)
   Clés : sk_ = clé de substitution (IDENTITY, sauf DimDate : AAAAMMJJ),
          bk_ = clé métier issue de la source. Membre inconnu : sk = -1.
   Les deux faits ne sont jamais joints directement : l'analyse croisée
   (drill-across) passe par des agrégats intermédiaires sur dimensions conformes.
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

/* ============================ DIMENSIONS CONFORMES ============================ */

/* DimDate - hiérarchies : Jour -> Mois -> Trimestre -> Semestre -> Année ; Jour -> Semaine ISO */
CREATE TABLE dw.DimDate
(
    sk_date            INT           NOT NULL,   -- AAAAMMJJ ; -1 = inconnue
    date_complete      DATE          NOT NULL,
    jour_du_mois       TINYINT       NOT NULL,
    jour_semaine_iso   TINYINT       NOT NULL,   -- 1 = lundi ... 7 = dimanche
    nom_jour           NVARCHAR(10)  NOT NULL,
    semaine_iso        TINYINT       NOT NULL,
    num_mois           TINYINT       NOT NULL,
    nom_mois           NVARCHAR(10)  NOT NULL,
    annee_mois         CHAR(7)       NOT NULL,   -- AAAA-MM
    trimestre          TINYINT       NOT NULL,
    semestre           TINYINT       NOT NULL,
    annee              SMALLINT      NOT NULL,
    est_weekend        BIT           NOT NULL,   -- vendredi et samedi (Algérie)
    est_ferie          BIT           NOT NULL,
    libelle_ferie      NVARCHAR(40)  NULL,
    type_jour          NVARCHAR(12)  NOT NULL,   -- Ouvrable / Week-end / Férié
    CONSTRAINT PK_DimDate PRIMARY KEY CLUSTERED (sk_date),
    CONSTRAINT UK_DimDate_date UNIQUE (date_complete),
    CONSTRAINT CK_DimDate_type CHECK (type_jour IN (N'Ouvrable', N'Week-end', N'Férié', N'Inconnu'))
);
GO

/* DimLigne - hiérarchie : Ligne -> Catégorie de ligne -> Réseau */
CREATE TABLE dw.DimLigne
(
    sk_ligne              INT IDENTITY(1,1) NOT NULL,
    bk_code_ligne         CHAR(7)       NOT NULL,
    nom_ligne             NVARCHAR(80)  NOT NULL,
    categorie_ligne       NVARCHAR(30)  NOT NULL,
    reseau                NVARCHAR(30)  NOT NULL,
    longueur_km           DECIMAL(5,2)  NULL,
    arret_controle        NVARCHAR(60)  NULL,
    heure_controle        TIME(0)       NULL,
    nb_services_planifies TINYINT       NULL,
    date_maj_etl          DATETIME2(0)  NOT NULL CONSTRAINT DF_DimLigne_maj DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimLigne PRIMARY KEY CLUSTERED (sk_ligne),
    CONSTRAINT UK_DimLigne_bk UNIQUE (bk_code_ligne)
);
GO

/* DimTrajet - hiérarchie : Trajet -> Ligne -> Catégorie de ligne -> Réseau (dénormalisée) */
CREATE TABLE dw.DimTrajet
(
    sk_trajet               INT IDENTITY(1,1) NOT NULL,
    bk_code_trajet          CHAR(7)       NOT NULL,
    code_ligne              CHAR(7)       NOT NULL,
    nom_ligne               NVARCHAR(80)  NOT NULL,
    categorie_ligne         NVARCHAR(30)  NOT NULL,
    reseau                  NVARCHAR(30)  NOT NULL,
    rang_service            TINYINT       NULL,
    heure_depart            TIME(0)       NULL,
    heure_passage_controle  TIME(0)       NULL,
    arret_controle          NVARCHAR(60)  NULL,
    code_vehicule_titulaire CHAR(7)       NULL,
    date_maj_etl            DATETIME2(0)  NOT NULL CONSTRAINT DF_DimTrajet_maj DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimTrajet PRIMARY KEY CLUSTERED (sk_trajet),
    CONSTRAINT UK_DimTrajet_bk UNIQUE (bk_code_trajet)
);
GO

/* DimTrancheHoraire - hiérarchie : Tranche -> Période (Pointe / Creuse) ; Tranche -> Demi-journée */
CREATE TABLE dw.DimTrancheHoraire
(
    sk_tranche       INT IDENTITY(1,1) NOT NULL,
    code_tranche     VARCHAR(4)    NOT NULL,
    libelle_tranche  NVARCHAR(40)  NOT NULL,
    heure_debut      TIME(0)       NOT NULL,
    heure_fin        TIME(0)       NOT NULL,
    periode          NVARCHAR(10)  NOT NULL,     -- Pointe / Creuse / Inconnue
    demi_journee     NVARCHAR(12)  NOT NULL,     -- Matin / Après-midi / Soir / Nuit
    ordre_affichage  TINYINT       NOT NULL,
    CONSTRAINT PK_DimTrancheHoraire PRIMARY KEY CLUSTERED (sk_tranche),
    CONSTRAINT UK_DimTranche_code UNIQUE (code_tranche),
    CONSTRAINT CK_DimTranche_bornes CHECK (heure_debut <= heure_fin)
);
GO

/* =========================== DIMENSIONS SPECIFIQUES =========================== */

/* DimVehicule - hiérarchie : Véhicule -> Type de véhicule -> Parc (statut) */
CREATE TABLE dw.DimVehicule
(
    sk_vehicule        INT IDENTITY(1,1) NOT NULL,
    bk_code_vehicule   CHAR(7)       NOT NULL,
    code_type          VARCHAR(5)    NOT NULL,
    libelle_type       NVARCHAR(40)  NOT NULL,
    capacite_totale    SMALLINT      NOT NULL,
    places_assises     SMALLINT      NOT NULL,
    energie            NVARCHAR(20)  NOT NULL,
    annee_mise_service SMALLINT      NULL,
    classe_age         NVARCHAR(20)  NOT NULL,
    statut_parc        NVARCHAR(20)  NOT NULL,
    date_maj_etl       DATETIME2(0)  NOT NULL CONSTRAINT DF_DimVehicule_maj DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimVehicule PRIMARY KEY CLUSTERED (sk_vehicule),
    CONSTRAINT UK_DimVehicule_bk UNIQUE (bk_code_vehicule)
);
GO

/* DimArret - hiérarchie : Arrêt -> Zone tarifaire -> Réseau */
CREATE TABLE dw.DimArret
(
    sk_arret           INT IDENTITY(1,1) NOT NULL,
    bk_code_arret      CHAR(7)       NOT NULL,
    nom_arret          NVARCHAR(60)  NOT NULL,
    zone_tarifaire     NVARCHAR(30)  NOT NULL,
    type_arret         NVARCHAR(30)  NOT NULL,
    reseau             NVARCHAR(30)  NOT NULL,
    est_point_controle BIT           NOT NULL,
    date_maj_etl       DATETIME2(0)  NOT NULL CONSTRAINT DF_DimArret_maj DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_DimArret PRIMARY KEY CLUSTERED (sk_arret),
    CONSTRAINT UK_DimArret_bk UNIQUE (bk_code_arret)
);
GO

/* ================================== FAITS ===================================== */

/* Processus 1 : exécution des courses et fréquentation (source OLTP) */
CREATE TABLE dw.FaitFrequentation
(
    id_fait_frequentation  BIGINT IDENTITY(1,1) NOT NULL,
    sk_date                INT       NOT NULL,
    sk_ligne               INT       NOT NULL,
    sk_trajet              INT       NOT NULL,
    sk_vehicule            INT       NOT NULL,   -- véhicule réel ; -1 si course annulée
    sk_tranche             INT       NOT NULL,
    bk_id_frequentation    INT       NOT NULL,   -- dimension dégénérée (traçabilité source)
    nb_passagers           INT       NOT NULL,   -- additive
    capacite_vehicule      INT       NOT NULL,   -- additive (capacité du véhicule réel ou prévu)
    capacite_realisee      INT       NOT NULL,   -- additive (0 si annulée)
    nb_trajets_planifies   TINYINT   NOT NULL,   -- additive
    nb_trajets_realises    TINYINT   NOT NULL,   -- additive
    nb_trajets_annules     TINYINT   NOT NULL,   -- additive
    flag_surcharge_85      BIT       NOT NULL,   -- charge >= 85 % de la capacité
    flag_surcharge_100     BIT       NOT NULL,   -- charge >= 100 % de la capacité
    id_lot_etl             INT       NOT NULL,
    CONSTRAINT PK_FaitFrequentation PRIMARY KEY CLUSTERED (id_fait_frequentation),
    CONSTRAINT UK_FaitFrequentation_grain UNIQUE (sk_trajet, sk_date),
    CONSTRAINT UK_FaitFrequentation_source UNIQUE (bk_id_frequentation),
    CONSTRAINT FK_FF_Date     FOREIGN KEY (sk_date)     REFERENCES dw.DimDate (sk_date),
    CONSTRAINT FK_FF_Ligne    FOREIGN KEY (sk_ligne)    REFERENCES dw.DimLigne (sk_ligne),
    CONSTRAINT FK_FF_Trajet   FOREIGN KEY (sk_trajet)   REFERENCES dw.DimTrajet (sk_trajet),
    CONSTRAINT FK_FF_Vehicule FOREIGN KEY (sk_vehicule) REFERENCES dw.DimVehicule (sk_vehicule),
    CONSTRAINT FK_FF_Tranche  FOREIGN KEY (sk_tranche)  REFERENCES dw.DimTrancheHoraire (sk_tranche),
    CONSTRAINT CK_FF_compteurs CHECK (nb_trajets_planifies = nb_trajets_realises + nb_trajets_annules),
    CONSTRAINT CK_FF_mesures CHECK (nb_passagers >= 0 AND capacite_realisee >= 0 AND capacite_vehicule >= 0)
);
GO
CREATE NONCLUSTERED INDEX IX_FF_ligne_date ON dw.FaitFrequentation (sk_ligne, sk_date)
    INCLUDE (nb_passagers, capacite_realisee, nb_trajets_realises, flag_surcharge_85, flag_surcharge_100);
CREATE NONCLUSTERED INDEX IX_FF_date ON dw.FaitFrequentation (sk_date);
CREATE NONCLUSTERED INDEX IX_FF_vehicule ON dw.FaitFrequentation (sk_vehicule);
CREATE NONCLUSTERED INDEX IX_FF_tranche ON dw.FaitFrequentation (sk_tranche);
GO

/* Processus 2 : contrôle de ponctualité (source : fichier externe) */
CREATE TABLE dw.FaitPonctualite
(
    id_fait_ponctualite             BIGINT IDENTITY(1,1) NOT NULL,
    bk_ref_releve                   VARCHAR(10)  NOT NULL,   -- dimension dégénérée
    sk_date                         INT          NOT NULL,
    sk_ligne                        INT          NOT NULL,
    sk_trajet                       INT          NOT NULL,
    sk_arret                        INT          NOT NULL,
    sk_tranche                      INT          NOT NULL,
    num_ligne_csv                   SMALLINT     NOT NULL,
    heure_prevue                    TIME(0)      NOT NULL,
    heure_reelle                    TIME(0)      NOT NULL,
    nb_releves                      TINYINT      NOT NULL,   -- additive (= 1)
    retard_declare_min              SMALLINT     NOT NULL,   -- Retard_Minutes du fichier (jamais écrasé)
    ecart_horaire_calcule_min       SMALLINT     NOT NULL,   -- Heure_Reelle - Heure_Prevue
    flag_ponctuel_5min              BIT          NOT NULL,   -- retard déclaré <= 5 min
    flag_ponctuel_10min             BIT          NOT NULL,   -- retard déclaré <= 10 min
    flag_ponctuel_15min             BIT          NOT NULL,   -- retard déclaré <= 15 min
    flag_incoherence_retard_horaire BIT          NOT NULL,   -- retard déclaré <> écart calculé
    flag_donnee_corrigee            BIT          NOT NULL,   -- ligne corrigée par l'ETL
    id_lot_etl                      INT          NOT NULL,
    CONSTRAINT PK_FaitPonctualite PRIMARY KEY CLUSTERED (id_fait_ponctualite),
    CONSTRAINT UK_FaitPonctualite_releve UNIQUE (bk_ref_releve),
    CONSTRAINT FK_FP_Date    FOREIGN KEY (sk_date)    REFERENCES dw.DimDate (sk_date),
    CONSTRAINT FK_FP_Ligne   FOREIGN KEY (sk_ligne)   REFERENCES dw.DimLigne (sk_ligne),
    CONSTRAINT FK_FP_Trajet  FOREIGN KEY (sk_trajet)  REFERENCES dw.DimTrajet (sk_trajet),
    CONSTRAINT FK_FP_Arret   FOREIGN KEY (sk_arret)   REFERENCES dw.DimArret (sk_arret),
    CONSTRAINT FK_FP_Tranche FOREIGN KEY (sk_tranche) REFERENCES dw.DimTrancheHoraire (sk_tranche),
    CONSTRAINT CK_FP_retard CHECK (retard_declare_min >= 0),
    CONSTRAINT CK_FP_nb CHECK (nb_releves = 1)
);
GO
CREATE NONCLUSTERED INDEX IX_FP_ligne_tranche ON dw.FaitPonctualite (sk_ligne, sk_tranche)
    INCLUDE (retard_declare_min, ecart_horaire_calcule_min, flag_ponctuel_5min, flag_ponctuel_10min);
CREATE NONCLUSTERED INDEX IX_FP_trajet_date ON dw.FaitPonctualite (sk_trajet, sk_date);
CREATE NONCLUSTERED INDEX IX_FP_date ON dw.FaitPonctualite (sk_date);
GO

SELECT t.name AS table_dw,
       CASE WHEN t.name LIKE 'Fait%' THEN 'Fait' ELSE 'Dimension' END AS role_table
FROM sys.tables AS t
WHERE SCHEMA_NAME(t.schema_id) = N'dw'
ORDER BY role_table DESC, t.name;
GO
