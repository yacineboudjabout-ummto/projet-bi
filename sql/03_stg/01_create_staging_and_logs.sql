/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/03_stg/01_create_staging_and_logs.sql
   Base    : BI04_Urbain_STG
   Rôle    : staging area transitoire et journalisation ETL.
     stg.<7 tables>         référentiels et fréquentation du lot en cours (depuis l'ODS)
     stg.PonctualiteRaw     relevés bruts du lot en cours (depuis ods.PonctualiteExterne)
     stg.PonctualiteClean   relevés VALIDE ou CORRIGE, typés, prêts pour l'entrepôt
     stg.RejetQuarantaine   relevés mis en QUARANTAINE ou REJETE, règle et motif
     etl.RegleQualite       catalogue des règles de qualité (DQ01..DQ15)
     etl.ExecutionLog       un enregistrement par lot
     etl.StepLog            une ligne par étape (volumes lus / insérés / mis à jour / rejetés)
     etl.AnomalieLog        une ligne par anomalie détectée sur un relevé
     etl.ErreurLog          erreurs capturées par les gestionnaires OnError des packages
     etl.EtatLot            sommes de contrôle de 8 objets en fin de lot (reproductibilité)
     etl.Parametre          dossier du projet, enregistré à la construction
   Les tables stg.* sont vidées au début de chaque lot : l'historique est dans l'ODS.
   L'entrepôt est chargé exclusivement depuis cette base.
   ============================================================================= */
USE [BI04_Urbain_STG];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET DATEFIRST 1;
SET DATEFORMAT ymd;
GO

/* ================================= REFERENTIELS ET FREQUENTATION DU LOT EN COURS */
CREATE TABLE stg.Ligne
(
    code_ligne          CHAR(7)        NOT NULL,
    nom_ligne           NVARCHAR(80)   NOT NULL,
    categorie_ligne     NVARCHAR(30)   NOT NULL,
    longueur_km         DECIMAL(5,2)   NOT NULL,
    date_mise_service   DATE           NOT NULL,
    est_active          BIT            NOT NULL,
    CONSTRAINT PK_stg_Ligne PRIMARY KEY CLUSTERED (code_ligne)
);
GO

CREATE TABLE stg.Arret
(
    code_arret          CHAR(7)        NOT NULL,
    nom_arret           NVARCHAR(60)   NOT NULL,
    zone_tarifaire      NVARCHAR(30)   NOT NULL,
    type_arret          NVARCHAR(30)   NOT NULL,
    CONSTRAINT PK_stg_Arret PRIMARY KEY CLUSTERED (code_arret)
);
GO

CREATE TABLE stg.TypeVehicule
(
    code_type           VARCHAR(5)     NOT NULL,
    libelle_type        NVARCHAR(40)   NOT NULL,
    capacite_totale     SMALLINT       NOT NULL,
    places_assises      SMALLINT       NOT NULL,
    CONSTRAINT PK_stg_TypeVehicule PRIMARY KEY CLUSTERED (code_type)
);
GO

CREATE TABLE stg.Vehicule
(
    code_vehicule       CHAR(7)        NOT NULL,
    code_type           VARCHAR(5)     NOT NULL,
    energie             NVARCHAR(20)   NOT NULL,
    annee_mise_service  SMALLINT       NOT NULL,
    statut_parc         NVARCHAR(20)   NOT NULL,
    CONSTRAINT PK_stg_Vehicule PRIMARY KEY CLUSTERED (code_vehicule)
);
GO

CREATE TABLE stg.Trajet
(
    code_trajet             CHAR(7)    NOT NULL,
    code_ligne              CHAR(7)    NOT NULL,
    rang_service            TINYINT    NOT NULL,
    heure_depart            TIME(0)    NOT NULL,
    code_vehicule_titulaire CHAR(7)    NOT NULL,
    est_actif               BIT        NOT NULL,
    CONSTRAINT PK_stg_Trajet PRIMARY KEY CLUSTERED (code_trajet)
);
GO

CREATE TABLE stg.HorairePlanifie
(
    id_horaire          INT            NOT NULL,
    code_trajet         CHAR(7)        NOT NULL,
    code_arret          CHAR(7)        NOT NULL,
    ordre_passage       TINYINT        NOT NULL,
    heure_prevue        TIME(0)        NOT NULL,
    est_point_controle  BIT            NOT NULL,
    CONSTRAINT PK_stg_HorairePlanifie PRIMARY KEY CLUSTERED (id_horaire)
);
GO

CREATE TABLE stg.Frequentation
(
    id_frequentation    INT            NOT NULL,
    code_trajet         CHAR(7)        NOT NULL,
    date_execution      DATE           NOT NULL,
    statut_execution    VARCHAR(8)     NOT NULL,
    code_vehicule_reel  CHAR(7)        NULL,
    nb_passagers        SMALLINT       NULL,
    motif_annulation    NVARCHAR(60)   NULL,
    CONSTRAINT PK_stg_Frequentation PRIMARY KEY CLUSTERED (id_frequentation),
    CONSTRAINT UK_stg_Frequentation UNIQUE (code_trajet, date_execution)
);
GO

/* ============================================ RELEVES DE PONCTUALITE */
CREATE TABLE stg.PonctualiteRaw
(
    num_ligne_csv    SMALLINT       NOT NULL,   -- n° de ligne physique dans le fichier (en-tête = 1)
    Ref_Releve       NVARCHAR(100)  NULL,
    Ref_Trajet       NVARCHAR(100)  NULL,
    Code_Ligne       NVARCHAR(100)  NULL,
    Date_Releve      NVARCHAR(100)  NULL,
    Arret            NVARCHAR(100)  NULL,
    Heure_Prevue     NVARCHAR(100)  NULL,
    Heure_Reelle     NVARCHAR(100)  NULL,
    Retard_Minutes   NVARCHAR(100)  NULL,
    id_lot           INT            NOT NULL,
    CONSTRAINT PK_PonctualiteRaw PRIMARY KEY CLUSTERED (num_ligne_csv)
);
GO

CREATE TABLE stg.PonctualiteClean
(
    num_ligne_csv              SMALLINT      NOT NULL,
    ref_releve                 VARCHAR(10)   NOT NULL,
    code_trajet                CHAR(7)       NOT NULL,
    code_ligne                 CHAR(7)       NOT NULL,
    date_releve                DATE          NOT NULL,
    code_arret                 CHAR(7)       NOT NULL,
    nom_arret                  NVARCHAR(60)  NOT NULL,
    heure_prevue               TIME(0)       NOT NULL,
    heure_reelle               TIME(0)       NOT NULL,
    retard_declare_min         SMALLINT      NOT NULL,
    ecart_horaire_calcule_min  SMALLINT      NOT NULL,
    statut_dq                  VARCHAR(10)   NOT NULL,
    flag_donnee_corrigee       BIT           NOT NULL,
    detail_corrections         NVARCHAR(400) NULL,
    id_lot                     INT           NOT NULL,
    CONSTRAINT PK_PonctualiteClean PRIMARY KEY CLUSTERED (num_ligne_csv),
    CONSTRAINT UK_PonctualiteClean_ref UNIQUE (ref_releve),
    CONSTRAINT CK_PonctualiteClean_statut CHECK (statut_dq IN ('VALIDE', 'CORRIGE'))
);
GO

CREATE TABLE stg.RejetQuarantaine
(
    num_ligne_csv    SMALLINT       NOT NULL,
    Ref_Releve       NVARCHAR(100)  NULL,
    Ref_Trajet       NVARCHAR(100)  NULL,
    Code_Ligne       NVARCHAR(100)  NULL,
    Date_Releve      NVARCHAR(100)  NULL,
    Arret            NVARCHAR(100)  NULL,
    Heure_Prevue     NVARCHAR(100)  NULL,
    Heure_Reelle     NVARCHAR(100)  NULL,
    Retard_Minutes   NVARCHAR(100)  NULL,
    decision         VARCHAR(12)    NOT NULL,
    codes_regles     VARCHAR(100)   NOT NULL,
    motif            NVARCHAR(400)  NOT NULL,
    id_lot           INT            NOT NULL,
    date_decision    DATETIME2(0)   NOT NULL CONSTRAINT DF_RQ_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_RejetQuarantaine PRIMARY KEY CLUSTERED (num_ligne_csv),
    CONSTRAINT CK_RejetQuarantaine_decision CHECK (decision IN ('QUARANTAINE', 'REJETE'))
);
GO

/* ============================================================== JOURNAUX */
CREATE TABLE etl.RegleQualite
(
    code_regle    VARCHAR(5)     NOT NULL,
    champ         VARCHAR(30)    NOT NULL,
    description   NVARCHAR(200)  NOT NULL,
    decision      VARCHAR(12)    NOT NULL,
    priorite      TINYINT        NOT NULL,   -- 3 = REJETE, 2 = QUARANTAINE, 1 = CORRIGE, 0 = SIGNALE
    CONSTRAINT PK_RegleQualite PRIMARY KEY CLUSTERED (code_regle),
    CONSTRAINT CK_RegleQualite_decision CHECK (decision IN ('REJETE', 'QUARANTAINE', 'CORRIGE', 'SIGNALE'))
);
GO

INSERT INTO etl.RegleQualite (code_regle, champ, description, decision, priorite)
VALUES
    ('DQ01', 'Ref_Releve',     N'Clé métier Ref_Releve en conflit (plusieurs relevés distincts portent la même référence)', 'QUARANTAINE', 2),
    ('DQ02', 'Ref_Trajet',     N'Référence de trajet non normalisée (espaces et/ou casse) : TRIM + UPPER', 'CORRIGE', 1),
    ('DQ03', 'Ref_Trajet',     N'Référence de trajet absente du référentiel OLTP (hors TRJ-001..TRJ-060)', 'REJETE', 3),
    ('DQ04', 'Code_Ligne',     N'Code ligne vide alors que le trajet est valide : déduit de oltp.Trajet', 'CORRIGE', 1),
    ('DQ05', 'Code_Ligne',     N'Code ligne absent du référentiel OLTP (hors LIG-001..LIG-012)', 'QUARANTAINE', 2),
    ('DQ06', 'Code_Ligne',     N'Code ligne valide mais incohérent avec la ligne du trajet', 'QUARANTAINE', 2),
    ('DQ07', 'Date_Releve',    N'Date valide dans un format non ISO (AAAA/MM/JJ, JJ-MM-AAAA, JJ/MM/AAAA) : convertie en AAAA-MM-JJ', 'CORRIGE', 1),
    ('DQ08', 'Date_Releve',    N'Date impossible ou non interprétable', 'REJETE', 3),
    ('DQ09', 'Date_Releve',    N'Date hors du semestre couvert (01/01/2026 - 30/06/2026)', 'REJETE', 3),
    ('DQ10', 'Arret',          N'Arrêt manquant ou absent du référentiel OLTP', 'QUARANTAINE', 2),
    ('DQ11', 'Heure',          N'Heure prévue ou réelle invalide (format HH:MM attendu)', 'QUARANTAINE', 2),
    ('DQ12', 'Retard_Minutes', N'Retard manquant, non numérique ou négatif', 'QUARANTAINE', 2),
    ('DQ13', 'Trajet+Date',    N'Exécution (trajet, date) absente de oltp.Frequentation ou annulée', 'QUARANTAINE', 2),
    ('DQ14', 'Arret+Heure',    N'Arrêt ou heure prévue incohérents avec le point de contrôle planifié du trajet', 'QUARANTAINE', 2),
    ('DQ15', 'Retard_Minutes', N'Retard déclaré différent de l''écart Heure_Reelle - Heure_Prevue : relevé chargé, drapeau positionné', 'SIGNALE', 0);
GO

CREATE TABLE etl.ExecutionLog
(
    id_lot              INT IDENTITY(1,1) NOT NULL,
    date_debut          DATETIME2(3)   NOT NULL CONSTRAINT DF_Exec_debut DEFAULT (SYSDATETIME()),
    date_fin            DATETIME2(3)   NULL,
    statut              VARCHAR(10)    NOT NULL CONSTRAINT DF_Exec_statut DEFAULT ('EN_COURS'),
    nb_lignes_source    INT            NULL,
    nb_valides          INT            NULL,
    nb_corrigees        INT            NULL,
    nb_quarantaine      INT            NULL,
    nb_rejetees         INT            NULL,
    nb_chargees_fait    INT            NULL,
    utilisateur         NVARCHAR(128)  NOT NULL CONSTRAINT DF_Exec_user DEFAULT (SUSER_SNAME()),
    moteur              VARCHAR(10)    NOT NULL CONSTRAINT DF_Exec_moteur DEFAULT ('SSIS'),   -- SSIS ou T-SQL (référence)
    commentaire         NVARCHAR(400)  NULL,
    CONSTRAINT PK_ExecutionLog PRIMARY KEY CLUSTERED (id_lot),
    CONSTRAINT CK_ExecutionLog_statut CHECK (statut IN ('EN_COURS', 'SUCCES', 'ECHEC'))
);
GO

CREATE TABLE etl.StepLog
(
    id_etape         INT IDENTITY(1,1) NOT NULL,
    id_lot           INT            NOT NULL,
    etape            VARCHAR(60)    NOT NULL,
    objet_cible      VARCHAR(60)    NOT NULL,
    operation        VARCHAR(30)    NOT NULL,
    nb_lues          INT            NOT NULL CONSTRAINT DF_Op_lues DEFAULT (0),
    nb_inserees      INT            NOT NULL CONSTRAINT DF_Op_ins DEFAULT (0),
    nb_mises_a_jour  INT            NOT NULL CONSTRAINT DF_Op_maj DEFAULT (0),
    nb_rejetees      INT            NOT NULL CONSTRAINT DF_Op_rej DEFAULT (0),
    message          NVARCHAR(400)  NULL,
    horodatage       DATETIME2(3)   NOT NULL CONSTRAINT DF_Op_horo DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_StepLog PRIMARY KEY CLUSTERED (id_etape),
    CONSTRAINT FK_StepLog_Lot FOREIGN KEY (id_lot) REFERENCES etl.ExecutionLog (id_lot)
);
GO

CREATE TABLE etl.AnomalieLog
(
    id_anomalie      INT IDENTITY(1,1) NOT NULL,
    id_lot           INT            NOT NULL,
    num_ligne_csv    SMALLINT       NOT NULL,
    ref_releve_brut  NVARCHAR(100)  NULL,
    champ            VARCHAR(30)    NOT NULL,
    valeur_brute     NVARCHAR(100)  NULL,
    code_regle       VARCHAR(5)     NOT NULL,
    decision         VARCHAR(12)    NOT NULL,
    valeur_corrigee  NVARCHAR(100)  NULL,
    commentaire      NVARCHAR(300)  NULL,
    horodatage       DATETIME2(3)   NOT NULL CONSTRAINT DF_Ano_horo DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_AnomalieLog PRIMARY KEY CLUSTERED (id_anomalie),
    CONSTRAINT FK_AnomalieLog_Lot FOREIGN KEY (id_lot) REFERENCES etl.ExecutionLog (id_lot),
    CONSTRAINT FK_AnomalieLog_Regle FOREIGN KEY (code_regle) REFERENCES etl.RegleQualite (code_regle)
);
GO
CREATE NONCLUSTERED INDEX IX_AnomalieLog_lot ON etl.AnomalieLog (id_lot, num_ligne_csv);
GO

CREATE TABLE etl.ErreurLog
(
    id_erreur        INT IDENTITY(1,1) NOT NULL,
    id_lot           INT            NULL,
    procedure_nom    NVARCHAR(128)  NULL,     -- tâche ou composant SSIS en erreur
    numero_erreur    INT            NULL,
    severite         INT            NULL,
    etat             INT            NULL,
    ligne            INT            NULL,
    message          NVARCHAR(4000) NULL,
    horodatage       DATETIME2(3)   NOT NULL CONSTRAINT DF_Err_horo DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ErreurLog PRIMARY KEY CLUSTERED (id_erreur)
);
GO

CREATE TABLE etl.EtatLot
(
    id_lot      INT          NOT NULL,
    objet       VARCHAR(40)  NOT NULL,
    nb_lignes   INT          NOT NULL,
    somme_ctrl  INT          NULL,
    CONSTRAINT PK_EtatLot PRIMARY KEY CLUSTERED (id_lot, objet),
    CONSTRAINT FK_EtatLot_Lot FOREIGN KEY (id_lot) REFERENCES etl.ExecutionLog (id_lot)
);
GO

CREATE TABLE etl.Parametre
(
    cle       VARCHAR(40)    NOT NULL,
    valeur    NVARCHAR(400)  NOT NULL,
    date_maj  DATETIME2(0)   NOT NULL CONSTRAINT DF_Parametre_date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Parametre PRIMARY KEY CLUSTERED (cle)
);
GO

SELECT SCHEMA_NAME(t.schema_id) AS schema_nom, t.name AS table_nom
FROM sys.tables AS t
WHERE SCHEMA_NAME(t.schema_id) IN (N'stg', N'etl')
ORDER BY schema_nom, table_nom;
GO
