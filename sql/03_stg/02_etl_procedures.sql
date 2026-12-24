/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/03_stg/02_etl_procedures.sql
   Base    : BI04_Urbain_STG
   Rôle    : procédures appelées par les tâches « Exécuter SQL » des packages SSIS
             et par la version T-SQL de référence (03_reference_tsql.sql).
     etl.usp_Initialiser_Lot           ouvre un lot (ou reprend celui du package parent)
     etl.usp_Journaliser_Etape         écriture dans etl.StepLog
     etl.usp_Cloturer_Extraction_ODS   OLTP = ODS (7 tables), fidélité du CSV, lot ODS complet
     etl.usp_Controler_Staging         ODS = STG (8 tables)
     etl.usp_Bilan_Qualite             balance 100 = valides + corrigés + quarantaine + rejets
     etl.usp_Charger_FaitFrequentation MERGE stg.Frequentation -> dw.FaitFrequentation
     etl.usp_Charger_FaitPonctualite   MERGE stg.PonctualiteClean -> dw.FaitPonctualite
     etl.usp_Cloturer_Lot              statut SUCCES, volumes, sommes de contrôle (etl.EtatLot)
     etl.usp_Journaliser_Erreur        gestionnaire OnError : etl.ErreurLog + statut ECHEC
   Les procédures qui écrivent dans BI04_Urbain_DWH ne lisent que BI04_Urbain_STG.
   Chaque MERGE ne met à jour une ligne que si au moins un attribut a changé
   (EXISTS ... EXCEPT) : une seconde exécution ne modifie rien.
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

/* ===================================================================== LOT */
CREATE OR ALTER PROCEDURE etl.usp_Initialiser_Lot
    @id_lot_parent INT,              -- lot transmis par Pkg_00_Master ; 0 si le package est lancé seul
    @commentaire   NVARCHAR(400),
    @moteur        VARCHAR(10) = 'SSIS'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @id_lot INT = @id_lot_parent;

    IF @id_lot IS NULL OR @id_lot = 0
    BEGIN
        INSERT INTO etl.ExecutionLog (commentaire, moteur) VALUES (@commentaire, @moteur);
        SET @id_lot = SCOPE_IDENTITY();
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM etl.ExecutionLog WHERE id_lot = @id_lot AND statut = 'EN_COURS')
        THROW 50030, N'Lot parent inconnu ou déjà clôturé.', 1;

    SELECT @id_lot AS id_lot;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Journaliser_Etape
    @id_lot          INT,
    @etape           VARCHAR(60),
    @objet_cible     VARCHAR(60),
    @operation       VARCHAR(30),
    @nb_lues         INT = 0,
    @nb_inserees     INT = 0,
    @nb_mises_a_jour INT = 0,
    @nb_rejetees     INT = 0,
    @message         NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.StepLog (id_lot, etape, objet_cible, operation, nb_lues, nb_inserees, nb_mises_a_jour, nb_rejetees, message)
    VALUES (@id_lot, @etape, @objet_cible, @operation,
            ISNULL(@nb_lues, 0), ISNULL(@nb_inserees, 0), ISNULL(@nb_mises_a_jour, 0), ISNULL(@nb_rejetees, 0), @message);
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Cloturer_Lot
    @id_lot_parent INT,              -- 0 : le package a ouvert le lot lui-même et le clôture
    @id_lot        INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @id_lot_parent IS NOT NULL AND @id_lot_parent <> 0
        RETURN;                      -- le lot appartient au package parent, qui le clôturera

    UPDATE etl.ExecutionLog
       SET date_fin = SYSDATETIME(),
           statut = 'SUCCES',
           nb_chargees_fait = CASE WHEN nb_lignes_source IS NULL THEN NULL
                                   ELSE (SELECT COUNT(*) FROM BI04_Urbain_DWH.dw.FaitPonctualite AS f
                                         JOIN stg.PonctualiteClean AS c ON c.ref_releve = f.bk_ref_releve) END
     WHERE id_lot = @id_lot;

    /* Sommes de contrôle de fin de lot : comparées d'un lot à l'autre par le script 05 */
    DELETE FROM etl.EtatLot WHERE id_lot = @id_lot;
    INSERT INTO etl.EtatLot (id_lot, objet, nb_lignes, somme_ctrl)
    SELECT @id_lot, 'dw.FaitFrequentation', COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.FaitFrequentation
    UNION ALL SELECT @id_lot, 'dw.FaitPonctualite', COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.FaitPonctualite
    UNION ALL SELECT @id_lot, 'dw.DimLigne',        COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.DimLigne
    UNION ALL SELECT @id_lot, 'dw.DimTrajet',       COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.DimTrajet
    UNION ALL SELECT @id_lot, 'dw.DimVehicule',     COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.DimVehicule
    UNION ALL SELECT @id_lot, 'dw.DimArret',        COUNT(*), CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM BI04_Urbain_DWH.dw.DimArret
    UNION ALL SELECT @id_lot, 'stg.PonctualiteClean', COUNT(*),
                     CHECKSUM_AGG(BINARY_CHECKSUM(num_ligne_csv, ref_releve, code_trajet, code_ligne, date_releve, retard_declare_min, statut_dq))
              FROM stg.PonctualiteClean
    UNION ALL SELECT @id_lot, 'stg.RejetQuarantaine', COUNT(*),
                     CHECKSUM_AGG(BINARY_CHECKSUM(num_ligne_csv, decision, codes_regles))
              FROM stg.RejetQuarantaine;

    SELECT id_lot, statut, nb_lignes_source, nb_valides, nb_corrigees, nb_quarantaine, nb_rejetees, nb_chargees_fait,
           DATEDIFF(MILLISECOND, date_debut, date_fin) AS duree_ms
    FROM etl.ExecutionLog
    WHERE id_lot = @id_lot;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Journaliser_Erreur
    @id_lot   INT,
    @source   NVARCHAR(128),
    @code     INT,
    @message  NVARCHAR(4000)
AS
BEGIN
    SET NOCOUNT ON;
    /* L'événement OnError remonte du package enfant au package maître : une même
       erreur n'est journalisée qu'une fois par lot. */
    IF NOT EXISTS (SELECT 1 FROM etl.ErreurLog
                   WHERE ISNULL(id_lot, 0) = ISNULL(@id_lot, 0) AND procedure_nom = @source
                     AND numero_erreur = @code AND message = @message)
        INSERT INTO etl.ErreurLog (id_lot, procedure_nom, numero_erreur, message)
        VALUES (NULLIF(@id_lot, 0), @source, @code, @message);

    UPDATE etl.ExecutionLog
       SET statut = 'ECHEC', date_fin = SYSDATETIME()
     WHERE id_lot = @id_lot AND statut = 'EN_COURS';
END;
GO

/* ============================================= SOURCES -> ODS (FIN D'EXTRACTION) */
CREATE OR ALTER PROCEDURE etl.usp_Cloturer_Extraction_ODS
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    /* Numéro de ligne physique du fichier : ordre d'insertion + en-tête */
    ;WITH n AS
    (
        SELECT num_ligne_csv, ROW_NUMBER() OVER (ORDER BY id_extraction) + 1 AS num
        FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @id_lot
    )
    UPDATE n SET num_ligne_csv = num;

    /* 1. OLTP = ODS : volumes et valeurs des 7 tables */
    DECLARE @c TABLE (ordre TINYINT, objet VARCHAR(60), nb_oltp INT, nb_ods INT, nb_ecarts INT);
    INSERT INTO @c
    SELECT 1, 'ods.Ligne', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Ligne), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_OLTP.oltp.Ligne
                                  EXCEPT SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 2, 'ods.Arret', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Arret), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_OLTP.oltp.Arret
                                  EXCEPT SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 3, 'ods.TypeVehicule', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.TypeVehicule), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_OLTP.oltp.TypeVehicule
                                  EXCEPT SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 4, 'ods.Vehicule', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Vehicule), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_OLTP.oltp.Vehicule
                                  EXCEPT SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 5, 'ods.Trajet', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Trajet), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_OLTP.oltp.Trajet
                                  EXCEPT SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 6, 'ods.HorairePlanifie', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.HorairePlanifie), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_OLTP.oltp.HorairePlanifie
                                  EXCEPT SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @id_lot) AS e)
    UNION ALL SELECT 7, 'ods.Frequentation', (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Frequentation), (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @id_lot),
           (SELECT COUNT(*) FROM (SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_OLTP.oltp.Frequentation
                                  EXCEPT SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @id_lot) AS e);

    INSERT INTO etl.StepLog (id_lot, etape, objet_cible, operation, nb_lues, nb_inserees)
    SELECT @id_lot, 'Sources vers ODS', objet, 'AJOUT DU LOT', nb_oltp, nb_ods
    FROM @c ORDER BY ordre;

    IF EXISTS (SELECT 1 FROM @c WHERE nb_oltp <> nb_ods OR nb_ecarts <> 0)
        THROW 50001, N'Copie OLTP -> ODS incomplète : volumes ou valeurs différents (voir etl.StepLog).', 1;

    /* 2. Fidélité de l'extraction du CSV (5 959 octets, UTF-8 avec BOM) :
       - 100 relevés, numérotés 2 à 101 comme les lignes physiques du fichier ;
       - empreinte : somme des longueurs de tous les champs = 4913 caractères
         (DATALENGTH / 2 : les espaces de fin sont comptés, contrairement à LEN) ;
       - libellés accentués intacts : 25 'Université' et 25 'Hôpital'. */
    DECLARE @nb INT, @nb_car INT, @nb_univ INT, @nb_hop INT, @min SMALLINT, @max SMALLINT;
    SELECT @nb = COUNT(*), @min = MIN(num_ligne_csv), @max = MAX(num_ligne_csv),
           @nb_car = SUM((DATALENGTH(Ref_Releve) + DATALENGTH(Ref_Trajet) + DATALENGTH(Code_Ligne) + DATALENGTH(Date_Releve)
                        + DATALENGTH(Arret) + DATALENGTH(Heure_Prevue) + DATALENGTH(Heure_Reelle) + DATALENGTH(Retard_Minutes)) / 2),
           @nb_univ = SUM(CASE WHEN Arret = N'Universit' + NCHAR(233) THEN 1 ELSE 0 END),
           @nb_hop  = SUM(CASE WHEN Arret = N'H' + NCHAR(244) + N'pital' THEN 1 ELSE 0 END)
    FROM BI04_Urbain_ODS.ods.PonctualiteExterne
    WHERE id_lot = @id_lot;

    DECLARE @msg NVARCHAR(400) = N'Lignes ' + CAST(ISNULL(@min, 0) AS NVARCHAR(5)) + N' à ' + CAST(ISNULL(@max, 0) AS NVARCHAR(5))
        + N' ; empreinte ' + CAST(ISNULL(@nb_car, 0) AS NVARCHAR(10)) + N' caractères ; Université ' + CAST(ISNULL(@nb_univ, 0) AS NVARCHAR(5))
        + N' ; Hôpital ' + CAST(ISNULL(@nb_hop, 0) AS NVARCHAR(5));
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Sources vers ODS', 'ods.PonctualiteExterne', 'EXTRACTION CSV', @nb, @nb, 0, 0, @msg;

    IF @nb <> 100 OR @min <> 2 OR @max <> 101 OR @nb_car <> 4913 OR @nb_univ <> 25 OR @nb_hop <> 25
        THROW 50002, N'Extraction non fidèle au CSV (volume ou encodage) : vérifier le fichier et la page de codes 65001 (UTF-8).', 1;

    /* 3. Le lot devient le lot courant de l'ODS */
    INSERT INTO BI04_Urbain_ODS.ods.LotExtraction (id_lot, nb_lignes_oltp, nb_lignes_csv)
    SELECT @id_lot, SUM(nb_ods), @nb FROM @c;
END;
GO

/* ================================================================ ODS -> STG */
CREATE OR ALTER PROCEDURE etl.usp_Controler_Staging
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @lot_ods INT = (SELECT MAX(id_lot) FROM BI04_Urbain_ODS.ods.LotExtraction);
    DECLARE @c TABLE (ordre TINYINT, objet VARCHAR(60), nb_ods INT, nb_stg INT);
    INSERT INTO @c
    SELECT 1, 'stg.Ligne', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.Ligne)
    UNION ALL SELECT 2, 'stg.Arret', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.Arret)
    UNION ALL SELECT 3, 'stg.TypeVehicule', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.TypeVehicule)
    UNION ALL SELECT 4, 'stg.Vehicule', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.Vehicule)
    UNION ALL SELECT 5, 'stg.Trajet', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.Trajet)
    UNION ALL SELECT 6, 'stg.HorairePlanifie', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.HorairePlanifie)
    UNION ALL SELECT 7, 'stg.Frequentation', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.Frequentation)
    UNION ALL SELECT 8, 'stg.PonctualiteRaw', (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @lot_ods), (SELECT COUNT(*) FROM stg.PonctualiteRaw);

    INSERT INTO etl.StepLog (id_lot, etape, objet_cible, operation, nb_lues, nb_inserees, message)
    SELECT @id_lot, 'ODS vers STG', objet, 'RECHARGEMENT', nb_ods, nb_stg, N'Lot ODS ' + CAST(@lot_ods AS NVARCHAR(10))
    FROM @c ORDER BY ordre;

    IF @lot_ods IS NULL OR EXISTS (SELECT 1 FROM @c WHERE nb_ods <> nb_stg)
        THROW 50003, N'Chargement ODS -> STG incomplet : volumes différents (voir etl.StepLog).', 1;
END;
GO

/* ===================================================== QUALITE (BILAN) */
CREATE OR ALTER PROCEDURE etl.usp_Bilan_Qualite
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @nb_source INT = (SELECT COUNT(*) FROM stg.PonctualiteRaw);
    DECLARE @nb_valides INT, @nb_corrigees INT, @nb_quarantaine INT, @nb_rejetees INT;

    SELECT @nb_valides   = ISNULL(SUM(CASE WHEN statut_dq = 'VALIDE'  THEN 1 ELSE 0 END), 0),
           @nb_corrigees = ISNULL(SUM(CASE WHEN statut_dq = 'CORRIGE' THEN 1 ELSE 0 END), 0)
    FROM stg.PonctualiteClean;
    SELECT @nb_quarantaine = ISNULL(SUM(CASE WHEN decision = 'QUARANTAINE' THEN 1 ELSE 0 END), 0),
           @nb_rejetees    = ISNULL(SUM(CASE WHEN decision = 'REJETE'      THEN 1 ELSE 0 END), 0)
    FROM stg.RejetQuarantaine;

    DECLARE @nb_anomalies INT = (SELECT COUNT(*) FROM etl.AnomalieLog WHERE id_lot = @id_lot);
    DECLARE @msg NVARCHAR(400) =
        N'Valides : ' + CAST(@nb_valides AS NVARCHAR(10)) + N' ; corrigés : ' + CAST(@nb_corrigees AS NVARCHAR(10))
      + N' ; quarantaine : ' + CAST(@nb_quarantaine AS NVARCHAR(10)) + N' ; rejetés : ' + CAST(@nb_rejetees AS NVARCHAR(10))
      + N' ; anomalies journalisées : ' + CAST(@nb_anomalies AS NVARCHAR(10));
    DECLARE @nb_clean INT = @nb_valides + @nb_corrigees;
    DECLARE @nb_ecart INT = @nb_quarantaine + @nb_rejetees;

    EXEC etl.usp_Journaliser_Etape @id_lot, 'Qualite ponctualite', 'stg.PonctualiteClean', 'CONTROLE DQ',
         @nb_source, @nb_clean, 0, @nb_ecart, @msg;

    UPDATE etl.ExecutionLog
       SET nb_lignes_source = @nb_source, nb_valides = @nb_valides, nb_corrigees = @nb_corrigees,
           nb_quarantaine = @nb_quarantaine, nb_rejetees = @nb_rejetees
     WHERE id_lot = @id_lot;

    IF @nb_source <> @nb_clean + @nb_ecart
        THROW 50010, N'Balance qualité non équilibrée : source <> valides + corrigés + quarantaine + rejetés.', 1;
END;
GO

/* ====================================================== FAIT FREQUENTATION */
CREATE OR ALTER PROCEDURE etl.usp_Charger_FaitFrequentation
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @actions TABLE (action_merge NVARCHAR(10) NOT NULL);
    DECLARE @lues INT, @ins INT, @maj INT, @inconnus INT;

    IF OBJECT_ID('tempdb..#src_freq') IS NOT NULL DROP TABLE #src_freq;

    SELECT
        f.id_frequentation                                        AS bk_id_frequentation,
        ISNULL(dd.sk_date, -1)                                    AS sk_date,
        ISNULL(dl.sk_ligne, -1)                                   AS sk_ligne,
        ISNULL(dt.sk_trajet, -1)                                  AS sk_trajet,
        ISNULL(dv.sk_vehicule, -1)                                AS sk_vehicule,
        ISNULL(th.sk_tranche, -1)                                 AS sk_tranche,
        CAST(ISNULL(f.nb_passagers, 0) AS INT)                    AS nb_passagers,
        CAST(COALESCE(tvr.capacite_totale, tvt.capacite_totale) AS INT) AS capacite_vehicule,
        CAST(CASE WHEN f.statut_execution = 'REALISE' THEN tvr.capacite_totale ELSE 0 END AS INT) AS capacite_realisee,
        CAST(1 AS TINYINT)                                        AS nb_trajets_planifies,
        CAST(CASE WHEN f.statut_execution = 'REALISE' THEN 1 ELSE 0 END AS TINYINT) AS nb_trajets_realises,
        CAST(CASE WHEN f.statut_execution = 'ANNULE'  THEN 1 ELSE 0 END AS TINYINT) AS nb_trajets_annules,
        CAST(CASE WHEN f.statut_execution = 'REALISE' AND f.nb_passagers * 100 >= 85 * tvr.capacite_totale THEN 1 ELSE 0 END AS BIT) AS flag_surcharge_85,
        CAST(CASE WHEN f.statut_execution = 'REALISE' AND f.nb_passagers >= tvr.capacite_totale THEN 1 ELSE 0 END AS BIT) AS flag_surcharge_100
    INTO #src_freq
    FROM stg.Frequentation AS f
    JOIN stg.Trajet AS t ON t.code_trajet = f.code_trajet
    JOIN stg.Vehicule AS vt ON vt.code_vehicule = t.code_vehicule_titulaire
    JOIN stg.TypeVehicule AS tvt ON tvt.code_type = vt.code_type
    LEFT JOIN stg.Vehicule AS vr ON vr.code_vehicule = f.code_vehicule_reel
    LEFT JOIN stg.TypeVehicule AS tvr ON tvr.code_type = vr.code_type
    LEFT JOIN BI04_Urbain_DWH.dw.DimDate AS dd ON dd.date_complete = f.date_execution
    LEFT JOIN BI04_Urbain_DWH.dw.DimLigne AS dl ON dl.bk_code_ligne = t.code_ligne
    LEFT JOIN BI04_Urbain_DWH.dw.DimTrajet AS dt ON dt.bk_code_trajet = t.code_trajet
    LEFT JOIN BI04_Urbain_DWH.dw.DimVehicule AS dv ON dv.bk_code_vehicule = f.code_vehicule_reel
    LEFT JOIN BI04_Urbain_DWH.dw.DimTrancheHoraire AS th
           ON th.sk_tranche <> -1
          AND dt.heure_passage_controle BETWEEN th.heure_debut AND th.heure_fin;

    SET @lues = @@ROWCOUNT;
    SELECT @inconnus = COUNT(*) FROM #src_freq
    WHERE sk_date = -1 OR sk_ligne = -1 OR sk_trajet = -1 OR sk_tranche = -1
       OR (sk_vehicule = -1 AND nb_trajets_realises = 1);

    MERGE BI04_Urbain_DWH.dw.FaitFrequentation AS t
    USING #src_freq AS s
       ON t.sk_trajet = s.sk_trajet AND t.sk_date = s.sk_date
    WHEN MATCHED AND EXISTS (SELECT t.sk_ligne, t.sk_vehicule, t.sk_tranche, t.bk_id_frequentation, t.nb_passagers,
                                    t.capacite_vehicule, t.capacite_realisee, t.nb_trajets_planifies, t.nb_trajets_realises,
                                    t.nb_trajets_annules, t.flag_surcharge_85, t.flag_surcharge_100
                             EXCEPT
                             SELECT s.sk_ligne, s.sk_vehicule, s.sk_tranche, s.bk_id_frequentation, s.nb_passagers,
                                    s.capacite_vehicule, s.capacite_realisee, s.nb_trajets_planifies, s.nb_trajets_realises,
                                    s.nb_trajets_annules, s.flag_surcharge_85, s.flag_surcharge_100)
        THEN UPDATE SET t.sk_ligne = s.sk_ligne, t.sk_vehicule = s.sk_vehicule, t.sk_tranche = s.sk_tranche,
                        t.bk_id_frequentation = s.bk_id_frequentation, t.nb_passagers = s.nb_passagers,
                        t.capacite_vehicule = s.capacite_vehicule, t.capacite_realisee = s.capacite_realisee,
                        t.nb_trajets_planifies = s.nb_trajets_planifies, t.nb_trajets_realises = s.nb_trajets_realises,
                        t.nb_trajets_annules = s.nb_trajets_annules, t.flag_surcharge_85 = s.flag_surcharge_85,
                        t.flag_surcharge_100 = s.flag_surcharge_100, t.id_lot_etl = @id_lot
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (sk_date, sk_ligne, sk_trajet, sk_vehicule, sk_tranche, bk_id_frequentation, nb_passagers,
                     capacite_vehicule, capacite_realisee, nb_trajets_planifies, nb_trajets_realises, nb_trajets_annules,
                     flag_surcharge_85, flag_surcharge_100, id_lot_etl)
             VALUES (s.sk_date, s.sk_ligne, s.sk_trajet, s.sk_vehicule, s.sk_tranche, s.bk_id_frequentation, s.nb_passagers,
                     s.capacite_vehicule, s.capacite_realisee, s.nb_trajets_planifies, s.nb_trajets_realises, s.nb_trajets_annules,
                     s.flag_surcharge_85, s.flag_surcharge_100, @id_lot)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @ins = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;

    DECLARE @msg NVARCHAR(400) = N'Clé de grain (sk_trajet, sk_date) ; lignes rattachées à un membre inconnu : '
        + CAST(@inconnus AS NVARCHAR(10));
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Faits', 'dw.FaitFrequentation', 'MERGE', @lues, @ins, @maj, 0, @msg;

    DROP TABLE #src_freq;
END;
GO

/* ======================================================= FAIT PONCTUALITE */
CREATE OR ALTER PROCEDURE etl.usp_Charger_FaitPonctualite
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @actions TABLE (action_merge NVARCHAR(10) NOT NULL);
    DECLARE @lues INT, @ins INT, @maj INT, @inconnus INT;

    IF OBJECT_ID('tempdb..#src_ponct') IS NOT NULL DROP TABLE #src_ponct;

    SELECT
        c.ref_releve                         AS bk_ref_releve,
        ISNULL(dd.sk_date, -1)               AS sk_date,
        ISNULL(dl.sk_ligne, -1)              AS sk_ligne,
        ISNULL(dt.sk_trajet, -1)             AS sk_trajet,
        ISNULL(da.sk_arret, -1)              AS sk_arret,
        ISNULL(th.sk_tranche, -1)            AS sk_tranche,
        c.num_ligne_csv,
        c.heure_prevue,
        c.heure_reelle,
        CAST(1 AS TINYINT)                   AS nb_releves,
        c.retard_declare_min,
        c.ecart_horaire_calcule_min,
        CAST(CASE WHEN c.retard_declare_min <= 5  THEN 1 ELSE 0 END AS BIT) AS flag_ponctuel_5min,
        CAST(CASE WHEN c.retard_declare_min <= 10 THEN 1 ELSE 0 END AS BIT) AS flag_ponctuel_10min,
        CAST(CASE WHEN c.retard_declare_min <= 15 THEN 1 ELSE 0 END AS BIT) AS flag_ponctuel_15min,
        CAST(CASE WHEN c.retard_declare_min <> c.ecart_horaire_calcule_min THEN 1 ELSE 0 END AS BIT) AS flag_incoherence_retard_horaire,
        c.flag_donnee_corrigee
    INTO #src_ponct
    FROM stg.PonctualiteClean AS c
    LEFT JOIN BI04_Urbain_DWH.dw.DimDate   AS dd ON dd.date_complete = c.date_releve
    LEFT JOIN BI04_Urbain_DWH.dw.DimLigne  AS dl ON dl.bk_code_ligne = c.code_ligne
    LEFT JOIN BI04_Urbain_DWH.dw.DimTrajet AS dt ON dt.bk_code_trajet = c.code_trajet
    LEFT JOIN BI04_Urbain_DWH.dw.DimArret  AS da ON da.bk_code_arret = c.code_arret
    LEFT JOIN BI04_Urbain_DWH.dw.DimTrancheHoraire AS th
           ON th.sk_tranche <> -1
          AND c.heure_prevue BETWEEN th.heure_debut AND th.heure_fin;

    SET @lues = @@ROWCOUNT;
    SELECT @inconnus = COUNT(*) FROM #src_ponct
    WHERE sk_date = -1 OR sk_ligne = -1 OR sk_trajet = -1 OR sk_arret = -1 OR sk_tranche = -1;

    MERGE BI04_Urbain_DWH.dw.FaitPonctualite AS t
    USING #src_ponct AS s
       ON t.bk_ref_releve = s.bk_ref_releve
    WHEN MATCHED AND EXISTS (SELECT t.sk_date, t.sk_ligne, t.sk_trajet, t.sk_arret, t.sk_tranche, t.num_ligne_csv, t.heure_prevue,
                                    t.heure_reelle, t.nb_releves, t.retard_declare_min, t.ecart_horaire_calcule_min,
                                    t.flag_ponctuel_5min, t.flag_ponctuel_10min, t.flag_ponctuel_15min,
                                    t.flag_incoherence_retard_horaire, t.flag_donnee_corrigee
                             EXCEPT
                             SELECT s.sk_date, s.sk_ligne, s.sk_trajet, s.sk_arret, s.sk_tranche, s.num_ligne_csv, s.heure_prevue,
                                    s.heure_reelle, s.nb_releves, s.retard_declare_min, s.ecart_horaire_calcule_min,
                                    s.flag_ponctuel_5min, s.flag_ponctuel_10min, s.flag_ponctuel_15min,
                                    s.flag_incoherence_retard_horaire, s.flag_donnee_corrigee)
        THEN UPDATE SET t.sk_date = s.sk_date, t.sk_ligne = s.sk_ligne, t.sk_trajet = s.sk_trajet, t.sk_arret = s.sk_arret,
                        t.sk_tranche = s.sk_tranche, t.num_ligne_csv = s.num_ligne_csv, t.heure_prevue = s.heure_prevue,
                        t.heure_reelle = s.heure_reelle, t.nb_releves = s.nb_releves, t.retard_declare_min = s.retard_declare_min,
                        t.ecart_horaire_calcule_min = s.ecart_horaire_calcule_min, t.flag_ponctuel_5min = s.flag_ponctuel_5min,
                        t.flag_ponctuel_10min = s.flag_ponctuel_10min, t.flag_ponctuel_15min = s.flag_ponctuel_15min,
                        t.flag_incoherence_retard_horaire = s.flag_incoherence_retard_horaire,
                        t.flag_donnee_corrigee = s.flag_donnee_corrigee, t.id_lot_etl = @id_lot
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (bk_ref_releve, sk_date, sk_ligne, sk_trajet, sk_arret, sk_tranche, num_ligne_csv, heure_prevue, heure_reelle,
                     nb_releves, retard_declare_min, ecart_horaire_calcule_min, flag_ponctuel_5min, flag_ponctuel_10min,
                     flag_ponctuel_15min, flag_incoherence_retard_horaire, flag_donnee_corrigee, id_lot_etl)
             VALUES (s.bk_ref_releve, s.sk_date, s.sk_ligne, s.sk_trajet, s.sk_arret, s.sk_tranche, s.num_ligne_csv, s.heure_prevue,
                     s.heure_reelle, s.nb_releves, s.retard_declare_min, s.ecart_horaire_calcule_min, s.flag_ponctuel_5min,
                     s.flag_ponctuel_10min, s.flag_ponctuel_15min, s.flag_incoherence_retard_horaire, s.flag_donnee_corrigee, @id_lot)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @ins = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;

    DECLARE @msg NVARCHAR(400) = N'Clé bk_ref_releve ; incohérences retard/horaire : '
        + CAST((SELECT SUM(CAST(flag_incoherence_retard_horaire AS INT)) FROM #src_ponct) AS NVARCHAR(10))
        + N' ; lignes rattachées à un membre inconnu : ' + CAST(@inconnus AS NVARCHAR(10));
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Faits', 'dw.FaitPonctualite', 'MERGE', @lues, @ins, @maj, 0, @msg;

    DROP TABLE #src_ponct;
END;
GO

SELECT name AS procedure_etl FROM sys.procedures WHERE SCHEMA_NAME(schema_id) = N'etl' ORDER BY name;
GO
