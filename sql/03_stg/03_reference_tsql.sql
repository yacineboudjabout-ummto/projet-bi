/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/03_stg/03_reference_tsql.sql
   Base    : BI04_Urbain_STG
   Rôle    : version T-SQL de référence du pipeline, équivalente aux packages SSIS :
             OLTP + CSV -> ODS -> STG -> DWH. Elle sert à contrôler le résultat de SSIS
             (les sommes de contrôle de fin de lot doivent être identiques) et de
             solution de secours sur un poste sans Integration Services.
     etl.usp_Ref_Sources_vers_ODS      équivalent de Pkg_01_OLTP_CSV_to_ODS
     etl.usp_Ref_ODS_vers_STG          équivalent de Pkg_02_ODS_to_STG
     etl.usp_Ref_Controler_Qualite     règles DQ01..DQ14 en T-SQL
     etl.usp_Ref_Charger_Dimensions    MERGE SCD Type 1 des 4 dimensions
     etl.usp_Ref_STG_vers_DWH          équivalent de Pkg_03_STG_to_DWH
     etl.usp_Ref_Executer_Pipeline     équivalent de Pkg_00_Master
   Lancement : sql/07_run_reference_tsql_sqlcmd.sql.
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

/* ============================================================ SOURCES -> ODS */
CREATE OR ALTER PROCEDURE etl.usp_Ref_Sources_vers_ODS
    @id_lot     INT,
    @chemin_csv NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    INSERT INTO BI04_Urbain_ODS.ods.Ligne (id_lot, code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active)
    SELECT @id_lot, code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_OLTP.oltp.Ligne;

    INSERT INTO BI04_Urbain_ODS.ods.Arret (id_lot, code_arret, nom_arret, zone_tarifaire, type_arret)
    SELECT @id_lot, code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_OLTP.oltp.Arret;

    INSERT INTO BI04_Urbain_ODS.ods.TypeVehicule (id_lot, code_type, libelle_type, capacite_totale, places_assises)
    SELECT @id_lot, code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_OLTP.oltp.TypeVehicule;

    INSERT INTO BI04_Urbain_ODS.ods.Vehicule (id_lot, code_vehicule, code_type, energie, annee_mise_service, statut_parc)
    SELECT @id_lot, code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_OLTP.oltp.Vehicule;

    INSERT INTO BI04_Urbain_ODS.ods.Trajet (id_lot, code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif)
    SELECT @id_lot, code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_OLTP.oltp.Trajet;

    INSERT INTO BI04_Urbain_ODS.ods.HorairePlanifie (id_lot, id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle)
    SELECT @id_lot, id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_OLTP.oltp.HorairePlanifie;

    INSERT INTO BI04_Urbain_ODS.ods.Frequentation (id_lot, id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation)
    SELECT @id_lot, id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_OLTP.oltp.Frequentation;

    /* Import brut du fichier : BULK INSERT lit le fichier avec les droits Windows de l'utilisateur */
    DELETE FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = 0;
    DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT BI04_Urbain_ODS.ods.vw_Import_CSV FROM ''' + REPLACE(@chemin_csv, N'''', N'''''')
        + N''' WITH (CODEPAGE = ''65001'', FIRSTROW = 2, FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0d0a'');';
    EXEC sys.sp_executesql @sql;

    /* Un champ vide du fichier est une chaîne vide, comme avec la source fichier plat SSIS */
    UPDATE BI04_Urbain_ODS.ods.PonctualiteExterne
       SET id_lot = @id_lot,
           Ref_Releve = ISNULL(Ref_Releve, N''), Ref_Trajet = ISNULL(Ref_Trajet, N''), Code_Ligne = ISNULL(Code_Ligne, N''),
           Date_Releve = ISNULL(Date_Releve, N''), Arret = ISNULL(Arret, N''), Heure_Prevue = ISNULL(Heure_Prevue, N''),
           Heure_Reelle = ISNULL(Heure_Reelle, N''), Retard_Minutes = ISNULL(Retard_Minutes, N'')
     WHERE id_lot = 0;

    EXEC etl.usp_Cloturer_Extraction_ODS @id_lot;
END;
GO

/* ================================================================ ODS -> STG */
CREATE OR ALTER PROCEDURE etl.usp_Ref_ODS_vers_STG
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @lot_ods INT = (SELECT MAX(id_lot) FROM BI04_Urbain_ODS.ods.LotExtraction);
    TRUNCATE TABLE stg.Frequentation;
    TRUNCATE TABLE stg.HorairePlanifie;
    TRUNCATE TABLE stg.Trajet;
    TRUNCATE TABLE stg.Vehicule;
    TRUNCATE TABLE stg.TypeVehicule;
    TRUNCATE TABLE stg.Arret;
    TRUNCATE TABLE stg.Ligne;
    TRUNCATE TABLE stg.PonctualiteRaw;

    INSERT INTO stg.Ligne (code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active)
    SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods;

    INSERT INTO stg.Arret (code_arret, nom_arret, zone_tarifaire, type_arret)
    SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods;

    INSERT INTO stg.TypeVehicule (code_type, libelle_type, capacite_totale, places_assises)
    SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods;

    INSERT INTO stg.Vehicule (code_vehicule, code_type, energie, annee_mise_service, statut_parc)
    SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods;

    INSERT INTO stg.Trajet (code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif)
    SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods;

    INSERT INTO stg.HorairePlanifie (id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle)
    SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods;

    INSERT INTO stg.Frequentation (id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation)
    SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods;

    INSERT INTO stg.PonctualiteRaw (num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes, id_lot)
    SELECT num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes, @id_lot
    FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @lot_ods;

    EXEC etl.usp_Controler_Staging @id_lot;
    EXEC etl.usp_Ref_Controler_Qualite @id_lot;
    EXEC etl.usp_Bilan_Qualite @id_lot;
END;
GO

/* ============================================ QUALITE DES DONNEES (PONCTUALITE) */
CREATE OR ALTER PROCEDURE etl.usp_Ref_Controler_Qualite
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @debut DATE = '20260101', @fin DATE = '20260630';

    /* La zone de travail est reconstruite à chaque lot (rejouabilité) */
    DELETE FROM stg.PonctualiteClean;
    DELETE FROM stg.RejetQuarantaine;

    IF OBJECT_ID('tempdb..#n') IS NOT NULL DROP TABLE #n;
    IF OBJECT_ID('tempdb..#a') IS NOT NULL DROP TABLE #a;

    /* ---------------------------------------- 1. Normalisation et typage contrôlé */
    SELECT
        r.num_ligne_csv,
        r.Ref_Releve, r.Ref_Trajet, r.Code_Ligne, r.Date_Releve, r.Arret, r.Heure_Prevue, r.Heure_Reelle, r.Retard_Minutes,
        k.ref_norm, k.trj_norm, k.lig_norm, k.date_txt, k.arret_txt, k.hp_txt, k.hr_txt, k.retard_txt,
        COUNT(*) OVER (PARTITION BY k.ref_norm) AS nb_meme_ref,
        fd.format_date,
        CASE fd.format_date
            WHEN 'AAAA-MM-JJ' THEN TRY_CONVERT(DATE, k.date_txt, 23)
            WHEN 'AAAA/MM/JJ' THEN TRY_CONVERT(DATE, k.date_txt, 111)
            WHEN 'JJ-MM-AAAA' THEN TRY_CONVERT(DATE, k.date_txt, 105)
            WHEN 'JJ/MM/AAAA' THEN TRY_CONVERT(DATE, k.date_txt, 103)
        END AS date_conv,
        /* JJ/MM/AAAA ambigu si la lecture MM/JJ/AAAA (style 101) est aussi une date valide et différente */
        CASE WHEN fd.format_date = 'JJ/MM/AAAA'
                  AND TRY_CONVERT(DATE, k.date_txt, 101) IS NOT NULL
                  AND TRY_CONVERT(DATE, k.date_txt, 103) IS NOT NULL
                  AND TRY_CONVERT(DATE, k.date_txt, 101) <> TRY_CONVERT(DATE, k.date_txt, 103)
             THEN 1 ELSE 0 END AS date_ambigue,
        CASE WHEN k.hp_txt LIKE '[0-2][0-9]:[0-5][0-9]' THEN TRY_CONVERT(TIME(0), k.hp_txt) END AS hp,
        CASE WHEN k.hr_txt LIKE '[0-2][0-9]:[0-5][0-9]' THEN TRY_CONVERT(TIME(0), k.hr_txt) END AS hr,
        CASE WHEN k.retard_txt <> '' AND k.retard_txt NOT LIKE '%[^0-9]%' AND LEN(k.retard_txt) <= 4
             THEN CAST(k.retard_txt AS SMALLINT) END AS retard,
        t.code_trajet  AS trajet_ref,
        t.code_ligne   AS ligne_du_trajet,
        l.code_ligne   AS ligne_ref,
        a.code_arret   AS arret_ref,
        a.nom_arret    AS nom_arret_ref,
        hc.code_arret  AS arret_controle_planifie,
        hc.heure_prevue AS heure_controle_planifiee
    INTO #n
    FROM stg.PonctualiteRaw AS r
    CROSS APPLY
    (
        SELECT
            UPPER(LTRIM(RTRIM(ISNULL(r.Ref_Releve, N''))))  AS ref_norm,
            UPPER(LTRIM(RTRIM(ISNULL(r.Ref_Trajet, N''))))  AS trj_norm,
            UPPER(LTRIM(RTRIM(ISNULL(r.Code_Ligne, N''))))  AS lig_norm,
            LTRIM(RTRIM(ISNULL(r.Date_Releve, N'')))         AS date_txt,
            LTRIM(RTRIM(ISNULL(r.Arret, N'')))               AS arret_txt,
            LTRIM(RTRIM(ISNULL(r.Heure_Prevue, N'')))        AS hp_txt,
            LTRIM(RTRIM(ISNULL(r.Heure_Reelle, N'')))        AS hr_txt,
            LTRIM(RTRIM(ISNULL(r.Retard_Minutes, N'')))      AS retard_txt
    ) AS k
    CROSS APPLY
    (
        SELECT CASE
            WHEN k.date_txt LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN 'AAAA-MM-JJ'
            WHEN k.date_txt LIKE '[0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]' THEN 'AAAA/MM/JJ'
            WHEN k.date_txt LIKE '[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]' THEN 'JJ-MM-AAAA'
            WHEN k.date_txt LIKE '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]' THEN 'JJ/MM/AAAA'
            ELSE 'INCONNU' END AS format_date
    ) AS fd
    LEFT JOIN stg.Trajet AS t ON t.code_trajet = k.trj_norm
    LEFT JOIN stg.Ligne  AS l ON l.code_ligne  = k.lig_norm
    LEFT JOIN stg.Arret  AS a ON a.nom_arret   = k.arret_txt AND k.arret_txt <> N''
    LEFT JOIN stg.HorairePlanifie AS hc ON hc.code_trajet = t.code_trajet AND hc.est_point_controle = 1;

    /* ------------------------------------------------- 2. Détection des anomalies */
    /* COLLATE DATABASE_DEFAULT : tempdb suit le classement du serveur, qui peut
       différer de celui de la base (sinon Msg 468 sur les comparaisons). */
    CREATE TABLE #a
    (
        num_ligne_csv   SMALLINT      NOT NULL,
        champ           VARCHAR(30)   COLLATE DATABASE_DEFAULT NOT NULL,
        valeur_brute    NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        code_regle      VARCHAR(5)    COLLATE DATABASE_DEFAULT NOT NULL,
        valeur_corrigee NVARCHAR(100) COLLATE DATABASE_DEFAULT NULL,
        commentaire     NVARCHAR(300) COLLATE DATABASE_DEFAULT NULL
    );

    /* DQ01 - conflit de clé métier */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Ref_Releve', Ref_Releve, 'DQ01', NULL,
           N'Référence portée par ' + CAST(nb_meme_ref AS NVARCHAR(5)) + N' relevés distincts (trajet ' + trj_norm + N')'
    FROM #n WHERE nb_meme_ref > 1;

    /* DQ02 - Ref_Trajet non normalisé : comparaison binaire (casse) et longueur (espaces) */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Ref_Trajet', Ref_Trajet, 'DQ02', trj_norm, N'Espaces et/ou casse corrigés (LTRIM/RTRIM + UPPER)'
    FROM #n
    WHERE ISNULL(Ref_Trajet, N'') COLLATE Latin1_General_BIN2 <> trj_norm COLLATE Latin1_General_BIN2
       OR DATALENGTH(ISNULL(Ref_Trajet, N'')) <> DATALENGTH(trj_norm);

    /* DQ03 - trajet inconnu du référentiel */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Ref_Trajet', Ref_Trajet, 'DQ03', NULL, N'Hors référentiel TRJ-001..TRJ-060'
    FROM #n WHERE trajet_ref IS NULL;

    /* DQ04 - code ligne vide, déduit du trajet */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Code_Ligne', Code_Ligne, 'DQ04', ligne_du_trajet, N'Déduit de oltp.Trajet (' + trajet_ref + N')'
    FROM #n WHERE lig_norm = N'' AND trajet_ref IS NOT NULL;

    /* DQ05 - code ligne renseigné mais inconnu */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Code_Ligne', Code_Ligne, 'DQ05', NULL,
           N'Hors référentiel LIG-001..LIG-012 (ligne attendue pour le trajet : ' + ISNULL(ligne_du_trajet, N'?') + N')'
    FROM #n WHERE lig_norm <> N'' AND ligne_ref IS NULL;

    /* DQ06 - code ligne valide mais incohérent avec le trajet */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Code_Ligne', Code_Ligne, 'DQ06', NULL, N'Ligne attendue : ' + ligne_du_trajet
    FROM #n WHERE ligne_ref IS NOT NULL AND trajet_ref IS NOT NULL AND ligne_ref <> ligne_du_trajet;

    /* DQ07 - date valide hors format ISO : convertie */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Date_Releve', Date_Releve, 'DQ07', CONVERT(NVARCHAR(10), date_conv, 23),
           N'Format ' + format_date + N' converti'
           + CASE WHEN date_ambigue = 1
                  THEN N' ; ambiguïté JJ/MM vs MM/JJ (' + CONVERT(NVARCHAR(10), TRY_CONVERT(DATE, date_txt, 101), 23)
                       + N') : hypothèse JJ/MM/AAAA retenue (convention française)'
                  ELSE N'' END
    FROM #n WHERE format_date <> 'AAAA-MM-JJ' AND date_conv IS NOT NULL;

    /* DQ08 - date impossible ou non interprétable */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Date_Releve', Date_Releve, 'DQ08', NULL,
           CASE WHEN format_date = 'INCONNU' THEN N'Format non reconnu'
                ELSE N'Date calendaire impossible (format ' + format_date + N')' END
    FROM #n WHERE date_conv IS NULL;

    /* DQ09 - date hors période d'étude */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Date_Releve', Date_Releve, 'DQ09', NULL, N'Hors période 2026-01-01 / 2026-06-30'
    FROM #n WHERE date_conv IS NOT NULL AND (date_conv < @debut OR date_conv > @fin);

    /* DQ10 - arrêt manquant ou inconnu */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Arret', Arret, 'DQ10', NULL,
           CASE WHEN arret_txt = N'' THEN N'Arrêt manquant' ELSE N'Arrêt absent du référentiel' END
    FROM #n WHERE arret_ref IS NULL;

    /* DQ11 - heures invalides */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Heure_Prevue', Heure_Prevue, 'DQ11', NULL, N'Heure prévue invalide (HH:MM attendu)'
    FROM #n WHERE hp IS NULL;
    INSERT INTO #a
    SELECT num_ligne_csv, 'Heure_Reelle', Heure_Reelle, 'DQ11', NULL, N'Heure réelle invalide (HH:MM attendu)'
    FROM #n WHERE hr IS NULL;

    /* DQ12 - retard manquant, non numérique ou négatif */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Retard_Minutes', Retard_Minutes, 'DQ12', NULL,
           CASE WHEN retard_txt = N'' THEN N'Retard manquant' ELSE N'Retard non numérique ou négatif' END
    FROM #n WHERE retard IS NULL;

    /* DQ13 - exécution absente ou annulée dans l'OLTP */
    INSERT INTO #a
    SELECT n.num_ligne_csv, 'Trajet+Date', n.trj_norm + N' / ' + CONVERT(NVARCHAR(10), n.date_conv, 23), 'DQ13', NULL,
           CASE WHEN f.id_frequentation IS NULL THEN N'Exécution absente de oltp.Frequentation'
                ELSE N'Exécution annulée dans oltp.Frequentation' END
    FROM #n AS n
    LEFT JOIN stg.Frequentation AS f ON f.code_trajet = n.trajet_ref AND f.date_execution = n.date_conv
    WHERE n.trajet_ref IS NOT NULL AND n.date_conv IS NOT NULL
      AND (f.id_frequentation IS NULL OR f.statut_execution <> 'REALISE');

    /* DQ14 - arrêt ou heure prévue incohérents avec le point de contrôle planifié */
    INSERT INTO #a
    SELECT num_ligne_csv, 'Arret+Heure', arret_txt + N' ' + hp_txt, 'DQ14', NULL,
           N'Point de contrôle planifié : ' + arret_controle_planifie + N' ' + CONVERT(NVARCHAR(5), heure_controle_planifiee, 108)
    FROM #n
    WHERE trajet_ref IS NOT NULL AND arret_ref IS NOT NULL AND hp IS NOT NULL
      AND (arret_ref <> arret_controle_planifie OR hp <> heure_controle_planifiee);

    /* ------------------------------------------- 3. Décision par relevé (priorité max) */
    IF OBJECT_ID('tempdb..#d') IS NOT NULL DROP TABLE #d;
    SELECT n.num_ligne_csv, MAX(ISNULL(rq.priorite, 0)) AS priorite_max
    INTO #d
    FROM #n AS n
    LEFT JOIN #a AS a ON a.num_ligne_csv = n.num_ligne_csv
    LEFT JOIN etl.RegleQualite AS rq ON rq.code_regle = a.code_regle
    GROUP BY n.num_ligne_csv;

    /* Journal détaillé des anomalies du lot */
    INSERT INTO etl.AnomalieLog (id_lot, num_ligne_csv, ref_releve_brut, champ, valeur_brute, code_regle, decision, valeur_corrigee, commentaire)
    SELECT @id_lot, a.num_ligne_csv, n.Ref_Releve, a.champ, a.valeur_brute, a.code_regle, rq.decision, a.valeur_corrigee, a.commentaire
    FROM #a AS a
    JOIN #n AS n ON n.num_ligne_csv = a.num_ligne_csv
    JOIN etl.RegleQualite AS rq ON rq.code_regle = a.code_regle;

    /* Relevés valides ou corrigés -> stg.PonctualiteClean */
    INSERT INTO stg.PonctualiteClean (num_ligne_csv, ref_releve, code_trajet, code_ligne, date_releve, code_arret, nom_arret,
                                      heure_prevue, heure_reelle, retard_declare_min, ecart_horaire_calcule_min,
                                      statut_dq, flag_donnee_corrigee, detail_corrections, id_lot)
    SELECT n.num_ligne_csv, CAST(n.ref_norm AS VARCHAR(10)), n.trajet_ref, n.ligne_du_trajet, n.date_conv, n.arret_ref, n.nom_arret_ref,
           n.hp, n.hr, n.retard, CAST(DATEDIFF(MINUTE, n.hp, n.hr) AS SMALLINT),
           CASE WHEN d.priorite_max = 1 THEN 'CORRIGE' ELSE 'VALIDE' END,
           CAST(CASE WHEN d.priorite_max = 1 THEN 1 ELSE 0 END AS BIT),
           (SELECT STRING_AGG(CAST(a.code_regle + N' ' + a.champ + N' : ''' + ISNULL(a.valeur_brute, N'') + N''' -> '''
                                   + ISNULL(a.valeur_corrigee, N'') + N'''' AS NVARCHAR(MAX)), N' ; ')
            FROM #a AS a WHERE a.num_ligne_csv = n.num_ligne_csv)
           , @id_lot
    FROM #n AS n
    JOIN #d AS d ON d.num_ligne_csv = n.num_ligne_csv
    WHERE d.priorite_max <= 1;

    /* Relevés en quarantaine ou rejetés -> stg.RejetQuarantaine (valeurs brutes conservées) */
    INSERT INTO stg.RejetQuarantaine (num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue,
                                      Heure_Reelle, Retard_Minutes, decision, codes_regles, motif, id_lot)
    SELECT n.num_ligne_csv, n.Ref_Releve, n.Ref_Trajet, n.Code_Ligne, n.Date_Releve, n.Arret, n.Heure_Prevue,
           n.Heure_Reelle, n.Retard_Minutes,
           CASE WHEN d.priorite_max = 3 THEN 'REJETE' ELSE 'QUARANTAINE' END,
           (SELECT STRING_AGG(a.code_regle, ',') WITHIN GROUP (ORDER BY a.code_regle) FROM #a AS a WHERE a.num_ligne_csv = n.num_ligne_csv),
           (SELECT STRING_AGG(CAST(a.code_regle + N' ' + ISNULL(a.commentaire, N'') AS NVARCHAR(MAX)), N' ; ') WITHIN GROUP (ORDER BY a.code_regle)
            FROM #a AS a WHERE a.num_ligne_csv = n.num_ligne_csv),
           @id_lot
    FROM #n AS n
    JOIN #d AS d ON d.num_ligne_csv = n.num_ligne_csv
    WHERE d.priorite_max >= 2;

    DROP TABLE #a;
    DROP TABLE #d;
    DROP TABLE #n;
END;
GO

/* ================================================================ STG -> DWH */
CREATE OR ALTER PROCEDURE etl.usp_Ref_Charger_Dimensions
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @actions TABLE (action_merge NVARCHAR(10) NOT NULL);
    DECLARE @lues INT, @ins INT, @maj INT;

    /* ---------------------------------------------------------------- DimLigne */
    ;WITH controle AS
    (
        SELECT t.code_ligne, a.nom_arret, h.heure_prevue,
               ROW_NUMBER() OVER (PARTITION BY t.code_ligne ORDER BY t.rang_service) AS rn
        FROM stg.Trajet AS t
        JOIN stg.HorairePlanifie AS h ON h.code_trajet = t.code_trajet AND h.est_point_controle = 1
        JOIN stg.Arret AS a ON a.code_arret = h.code_arret
    ),
    src AS
    (
        SELECT l.code_ligne, l.nom_ligne, l.categorie_ligne, CAST(N'Réseau urbain' AS NVARCHAR(30)) AS reseau,
               l.longueur_km, c.nom_arret AS arret_controle, c.heure_prevue AS heure_controle,
               CAST((SELECT COUNT(*) FROM stg.Trajet AS t WHERE t.code_ligne = l.code_ligne AND t.est_actif = 1) AS TINYINT) AS nb_services
        FROM stg.Ligne AS l
        LEFT JOIN controle AS c ON c.code_ligne = l.code_ligne AND c.rn = 1
    )
    MERGE BI04_Urbain_DWH.dw.DimLigne AS t
    USING src AS s
       ON t.bk_code_ligne = s.code_ligne
    WHEN MATCHED AND EXISTS (SELECT t.nom_ligne, t.categorie_ligne, t.reseau, t.longueur_km, t.arret_controle, t.heure_controle, t.nb_services_planifies
                             EXCEPT
                             SELECT s.nom_ligne, s.categorie_ligne, s.reseau, s.longueur_km, s.arret_controle, s.heure_controle, s.nb_services)
        THEN UPDATE SET t.nom_ligne = s.nom_ligne, t.categorie_ligne = s.categorie_ligne, t.reseau = s.reseau,
                        t.longueur_km = s.longueur_km, t.arret_controle = s.arret_controle, t.heure_controle = s.heure_controle,
                        t.nb_services_planifies = s.nb_services, t.date_maj_etl = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (bk_code_ligne, nom_ligne, categorie_ligne, reseau, longueur_km, arret_controle, heure_controle, nb_services_planifies)
             VALUES (s.code_ligne, s.nom_ligne, s.categorie_ligne, s.reseau, s.longueur_km, s.arret_controle, s.heure_controle, s.nb_services)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @lues = (SELECT COUNT(*) FROM stg.Ligne),
           @ins  = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj  = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Dimensions', 'dw.DimLigne', 'MERGE SCD1', @lues, @ins, @maj, 0, NULL;
    DELETE FROM @actions;

    /* --------------------------------------------------------------- DimTrajet */
    ;WITH src AS
    (
        SELECT t.code_trajet, t.code_ligne, l.nom_ligne, l.categorie_ligne, CAST(N'Réseau urbain' AS NVARCHAR(30)) AS reseau,
               t.rang_service, t.heure_depart, h.heure_prevue AS heure_passage_controle, a.nom_arret AS arret_controle,
               t.code_vehicule_titulaire
        FROM stg.Trajet AS t
        JOIN stg.Ligne AS l ON l.code_ligne = t.code_ligne
        LEFT JOIN stg.HorairePlanifie AS h ON h.code_trajet = t.code_trajet AND h.est_point_controle = 1
        LEFT JOIN stg.Arret AS a ON a.code_arret = h.code_arret
    )
    MERGE BI04_Urbain_DWH.dw.DimTrajet AS t
    USING src AS s
       ON t.bk_code_trajet = s.code_trajet
    WHEN MATCHED AND EXISTS (SELECT t.code_ligne, t.nom_ligne, t.categorie_ligne, t.reseau, t.rang_service, t.heure_depart,
                                    t.heure_passage_controle, t.arret_controle, t.code_vehicule_titulaire
                             EXCEPT
                             SELECT s.code_ligne, s.nom_ligne, s.categorie_ligne, s.reseau, s.rang_service, s.heure_depart,
                                    s.heure_passage_controle, s.arret_controle, s.code_vehicule_titulaire)
        THEN UPDATE SET t.code_ligne = s.code_ligne, t.nom_ligne = s.nom_ligne, t.categorie_ligne = s.categorie_ligne,
                        t.reseau = s.reseau, t.rang_service = s.rang_service, t.heure_depart = s.heure_depart,
                        t.heure_passage_controle = s.heure_passage_controle, t.arret_controle = s.arret_controle,
                        t.code_vehicule_titulaire = s.code_vehicule_titulaire, t.date_maj_etl = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (bk_code_trajet, code_ligne, nom_ligne, categorie_ligne, reseau, rang_service, heure_depart,
                     heure_passage_controle, arret_controle, code_vehicule_titulaire)
             VALUES (s.code_trajet, s.code_ligne, s.nom_ligne, s.categorie_ligne, s.reseau, s.rang_service, s.heure_depart,
                     s.heure_passage_controle, s.arret_controle, s.code_vehicule_titulaire)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @lues = (SELECT COUNT(*) FROM stg.Trajet),
           @ins  = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj  = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Dimensions', 'dw.DimTrajet', 'MERGE SCD1', @lues, @ins, @maj, 0, NULL;
    DELETE FROM @actions;

    /* ------------------------------------------------------------- DimVehicule */
    ;WITH src AS
    (
        SELECT v.code_vehicule, v.code_type, tv.libelle_type, tv.capacite_totale, tv.places_assises, v.energie,
               v.annee_mise_service,
               CAST(CASE WHEN 2026 - v.annee_mise_service < 5 THEN N'Moins de 5 ans'
                         WHEN 2026 - v.annee_mise_service <= 10 THEN N'5 à 10 ans'
                         ELSE N'Plus de 10 ans' END AS NVARCHAR(20)) AS classe_age,
               v.statut_parc
        FROM stg.Vehicule AS v
        JOIN stg.TypeVehicule AS tv ON tv.code_type = v.code_type
    )
    MERGE BI04_Urbain_DWH.dw.DimVehicule AS t
    USING src AS s
       ON t.bk_code_vehicule = s.code_vehicule
    WHEN MATCHED AND EXISTS (SELECT t.code_type, t.libelle_type, t.capacite_totale, t.places_assises, t.energie,
                                    t.annee_mise_service, t.classe_age, t.statut_parc
                             EXCEPT
                             SELECT s.code_type, s.libelle_type, s.capacite_totale, s.places_assises, s.energie,
                                    s.annee_mise_service, s.classe_age, s.statut_parc)
        THEN UPDATE SET t.code_type = s.code_type, t.libelle_type = s.libelle_type, t.capacite_totale = s.capacite_totale,
                        t.places_assises = s.places_assises, t.energie = s.energie, t.annee_mise_service = s.annee_mise_service,
                        t.classe_age = s.classe_age, t.statut_parc = s.statut_parc, t.date_maj_etl = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (bk_code_vehicule, code_type, libelle_type, capacite_totale, places_assises, energie,
                     annee_mise_service, classe_age, statut_parc)
             VALUES (s.code_vehicule, s.code_type, s.libelle_type, s.capacite_totale, s.places_assises, s.energie,
                     s.annee_mise_service, s.classe_age, s.statut_parc)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @lues = (SELECT COUNT(*) FROM stg.Vehicule),
           @ins  = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj  = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Dimensions', 'dw.DimVehicule', 'MERGE SCD1', @lues, @ins, @maj, 0, NULL;
    DELETE FROM @actions;

    /* ---------------------------------------------------------------- DimArret */
    ;WITH src AS
    (
        SELECT a.code_arret, a.nom_arret, a.zone_tarifaire, a.type_arret, CAST(N'Réseau urbain' AS NVARCHAR(30)) AS reseau,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM stg.HorairePlanifie AS h
                                      WHERE h.code_arret = a.code_arret AND h.est_point_controle = 1)
                         THEN 1 ELSE 0 END AS BIT) AS est_point_controle
        FROM stg.Arret AS a
    )
    MERGE BI04_Urbain_DWH.dw.DimArret AS t
    USING src AS s
       ON t.bk_code_arret = s.code_arret
    WHEN MATCHED AND EXISTS (SELECT t.nom_arret, t.zone_tarifaire, t.type_arret, t.reseau, t.est_point_controle
                             EXCEPT
                             SELECT s.nom_arret, s.zone_tarifaire, s.type_arret, s.reseau, s.est_point_controle)
        THEN UPDATE SET t.nom_arret = s.nom_arret, t.zone_tarifaire = s.zone_tarifaire, t.type_arret = s.type_arret,
                        t.reseau = s.reseau, t.est_point_controle = s.est_point_controle, t.date_maj_etl = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (bk_code_arret, nom_arret, zone_tarifaire, type_arret, reseau, est_point_controle)
             VALUES (s.code_arret, s.nom_arret, s.zone_tarifaire, s.type_arret, s.reseau, s.est_point_controle)
    OUTPUT $action INTO @actions (action_merge);

    SELECT @lues = (SELECT COUNT(*) FROM stg.Arret),
           @ins  = SUM(CASE WHEN action_merge = N'INSERT' THEN 1 ELSE 0 END),
           @maj  = SUM(CASE WHEN action_merge = N'UPDATE' THEN 1 ELSE 0 END)
    FROM @actions;
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Dimensions', 'dw.DimArret', 'MERGE SCD1', @lues, @ins, @maj, 0, NULL;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Ref_STG_vers_DWH
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC etl.usp_Ref_Charger_Dimensions @id_lot;
    EXEC etl.usp_Charger_FaitFrequentation @id_lot;
    EXEC etl.usp_Charger_FaitPonctualite @id_lot;
END;
GO

/* ============================================================ ORCHESTRATION */
CREATE OR ALTER PROCEDURE etl.usp_Ref_Executer_Pipeline
    @chemin_csv NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_lot INT;
    DECLARE @l TABLE (id_lot INT);
    INSERT INTO @l EXEC etl.usp_Initialiser_Lot 0, N'Version T-SQL de référence : OLTP + CSV -> ODS -> STG -> DWH', 'T-SQL';
    SELECT @id_lot = id_lot FROM @l;

    BEGIN TRY
        BEGIN TRANSACTION;
            EXEC etl.usp_Ref_Sources_vers_ODS @id_lot, @chemin_csv;
            EXEC etl.usp_Ref_ODS_vers_STG @id_lot;
            EXEC etl.usp_Ref_STG_vers_DWH @id_lot;
        COMMIT TRANSACTION;
        EXEC etl.usp_Cloturer_Lot 0, @id_lot;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @p NVARCHAR(128) = ERROR_PROCEDURE(), @n INT = ERROR_NUMBER(), @m NVARCHAR(4000) = ERROR_MESSAGE();
        EXEC etl.usp_Journaliser_Erreur @id_lot, @p, @n, @m;
        THROW;
    END CATCH;
END;
GO

SELECT name AS procedure_reference FROM sys.procedures
WHERE SCHEMA_NAME(schema_id) = N'etl' AND name LIKE N'usp[_]Ref[_]%' ORDER BY name;
GO
