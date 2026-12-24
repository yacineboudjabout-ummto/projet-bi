/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/06_controles/01_controles_qualite_et_bilan.sql
   Base    : BI04_Urbain_DWH
   Rôle    : bilan chiffré et contrôles automatiques de la solution.
     A. Bilan des anomalies : 87 valides + 5 corrigés + 6 quarantaine + 2 rejetés = 100
     B. Cohérence Retard_Minutes / (Heure_Reelle - Heure_Prevue)
     C. Intégrité : CSV <-> OLTP, clés, doublons, membres inconnus, faits
     D. Reproductibilité : deux exécutions successives du package SSIS Pkg_00_Master
        (0 insertion, 0 mise à jour, compteurs et sommes de contrôle identiques)
     E. Séparation et enchaînement des 4 bases OLTP -> ODS -> STG -> DWH
     F. Tableau récapitulatif OK / KO (erreur levée si un contrôle échoue)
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

IF OBJECT_ID('tempdb..#controles') IS NOT NULL DROP TABLE #controles;
CREATE TABLE #controles
(
    id_controle  INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    domaine      NVARCHAR(40)  COLLATE DATABASE_DEFAULT NOT NULL,
    controle     NVARCHAR(200) COLLATE DATABASE_DEFAULT NOT NULL,
    attendu      NVARCHAR(60)  COLLATE DATABASE_DEFAULT NOT NULL,
    obtenu       NVARCHAR(60)  COLLATE DATABASE_DEFAULT NULL,
    resultat     AS (CASE WHEN attendu = obtenu THEN 'OK' ELSE 'KO' END)
);
GO

/* ============================================ A. BILAN CHIFFRE DES ANOMALIES */
SELECT ordre, decision, nb_releves, part_pct, destination
FROM bi.vw_Bilan_Qualite
ORDER BY ordre;

SELECT num_ligne_csv, ref_releve_brut, champ, valeur_brute, code_regle, decision_regle,
       decision_finale_releve, valeur_corrigee, commentaire
FROM bi.vw_Anomalies_Detail
ORDER BY num_ligne_csv, code_regle;

SELECT r.code_regle, r.champ, r.decision, COUNT(a.code_regle) AS nb_lignes_concernees
FROM BI04_Urbain_STG.etl.RegleQualite AS r
LEFT JOIN bi.vw_Anomalies_Detail AS a ON a.code_regle = r.code_regle
GROUP BY r.code_regle, r.champ, r.decision
ORDER BY r.code_regle;

INSERT INTO #controles (domaine, controle, attendu, obtenu)
SELECT N'A. Bilan', N'Relevés valides inchangés', N'87', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.stg.PonctualiteClean WHERE statut_dq = 'VALIDE'
UNION ALL
SELECT N'A. Bilan', N'Relevés corrigés', N'5', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.stg.PonctualiteClean WHERE statut_dq = 'CORRIGE'
UNION ALL
SELECT N'A. Bilan', N'Relevés chargés dans dw.FaitPonctualite', N'92', CAST(COUNT(*) AS NVARCHAR(60)) FROM dw.FaitPonctualite
UNION ALL
SELECT N'A. Bilan', N'Relevés en quarantaine', N'6', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.stg.RejetQuarantaine WHERE decision = 'QUARANTAINE'
UNION ALL
SELECT N'A. Bilan', N'Relevés rejetés', N'2', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.stg.RejetQuarantaine WHERE decision = 'REJETE'
UNION ALL
SELECT N'A. Bilan', N'Balance 87 + 5 + 6 + 2 = 100',
       N'100',
       CAST((SELECT COUNT(*) FROM BI04_Urbain_STG.stg.PonctualiteClean) + (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.RejetQuarantaine) AS NVARCHAR(60))
UNION ALL
SELECT N'A. Bilan', N'Lignes CSV concernées par une anomalie (12 anomalies)', N'13',
       CAST(COUNT(DISTINCT num_ligne_csv) AS NVARCHAR(60)) FROM bi.vw_Anomalies_Detail
UNION ALL
SELECT N'A. Bilan', N'Relevés corrigés marqués flag_donnee_corrigee dans le fait', N'5',
       CAST(SUM(CAST(flag_donnee_corrigee AS INT)) AS NVARCHAR(60)) FROM dw.FaitPonctualite;
GO

/* ===================== B. COHERENCE RETARD DECLARE / ECART HORAIRE CALCULE */
SELECT ordre, perimetre, nb_releves, nb_concordants, nb_divergents, nb_non_comparables, ecart_hr_hp_min, ecart_hr_hp_max
FROM bi.vw_Coherence_Retard_Horaire
ORDER BY ordre;

SELECT retard_declare_min, COUNT(*) AS nb_releves
FROM dw.FaitPonctualite
GROUP BY retard_declare_min
ORDER BY retard_declare_min;

INSERT INTO #controles (domaine, controle, attendu, obtenu)
SELECT N'B. Retard vs HR-HP', N'Fichier brut : relevés concordants', N'5', CAST(nb_concordants AS NVARCHAR(60))
FROM bi.vw_Coherence_Retard_Horaire WHERE ordre = 1
UNION ALL
SELECT N'B. Retard vs HR-HP', N'Fichier brut : relevés non comparables (PON-054, PON-070)', N'2', CAST(nb_non_comparables AS NVARCHAR(60))
FROM bi.vw_Coherence_Retard_Horaire WHERE ordre = 1
UNION ALL
SELECT N'B. Retard vs HR-HP', N'Écart HR-HP constant (min = max = 10) sur les horaires valides', N'10-10',
       CAST(ecart_hr_hp_min AS NVARCHAR(10)) + N'-' + CAST(ecart_hr_hp_max AS NVARCHAR(10))
FROM bi.vw_Coherence_Retard_Horaire WHERE ordre = 1
UNION ALL
SELECT N'B. Retard vs HR-HP', N'Relevés chargés concordants', N'4', CAST(nb_concordants AS NVARCHAR(60))
FROM bi.vw_Coherence_Retard_Horaire WHERE ordre = 2
UNION ALL
SELECT N'B. Retard vs HR-HP', N'Relevés chargés divergents (flag_incoherence_retard_horaire = 1)', N'88', CAST(nb_divergents AS NVARCHAR(60))
FROM bi.vw_Coherence_Retard_Horaire WHERE ordre = 2
UNION ALL
SELECT N'B. Retard vs HR-HP', N'Retard déclaré conservé (plage 0 à 20, jamais remplacé par 10)', N'0-20',
       CAST(MIN(retard_declare_min) AS NVARCHAR(10)) + N'-' + CAST(MAX(retard_declare_min) AS NVARCHAR(10))
FROM dw.FaitPonctualite;
GO

/* =================================================== C. CONTROLES D'INTEGRITE */
INSERT INTO #controles (domaine, controle, attendu, obtenu)
/* RG12 : aucune colonne de retard ou d'heure réelle dans le schéma oltp */
SELECT N'C. Intégrité', N'Colonnes retard / heure réelle présentes dans oltp.*', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_OLTP.sys.columns AS c
JOIN BI04_Urbain_OLTP.sys.tables  AS t ON t.object_id = c.object_id
JOIN BI04_Urbain_OLTP.sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name = N'oltp'
  AND (c.name LIKE N'%retard%' OR c.name LIKE N'%heure_reel%' OR c.name LIKE N'%ponctu%')
UNION ALL
/* Couples (trajet, date) des relevés chargés présents et réalisés dans l'OLTP */
SELECT N'C. Intégrité', N'Couples (trajet, date) chargés présents et REALISE dans oltp.Frequentation', N'92/92',
       CAST(SUM(CASE WHEN f.statut_execution = 'REALISE' THEN 1 ELSE 0 END) AS NVARCHAR(10)) + N'/' + CAST(COUNT(*) AS NVARCHAR(10))
FROM BI04_Urbain_STG.stg.PonctualiteClean AS c
LEFT JOIN BI04_Urbain_OLTP.oltp.Frequentation AS f ON f.code_trajet = c.code_trajet AND f.date_execution = c.date_releve
UNION ALL
/* Couples interprétables de tout le fichier (98 = 100 - TRJ-999 - 31/02/2026) */
SELECT N'C. Intégrité', N'Couples interprétables du CSV présents et jamais ANNULE dans l''OLTP', N'98/98',
       CAST(SUM(CASE WHEN f.statut_execution = 'REALISE' THEN 1 ELSE 0 END) AS NVARCHAR(10)) + N'/' + CAST(COUNT(*) AS NVARCHAR(10))
FROM
(
    SELECT UPPER(LTRIM(RTRIM(r.Ref_Trajet))) AS code_trajet,
           COALESCE(CASE WHEN LTRIM(RTRIM(r.Date_Releve)) LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, LTRIM(RTRIM(r.Date_Releve)), 23) END,
                    CASE WHEN LTRIM(RTRIM(r.Date_Releve)) LIKE '[0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]' THEN TRY_CONVERT(DATE, LTRIM(RTRIM(r.Date_Releve)), 111) END,
                    CASE WHEN LTRIM(RTRIM(r.Date_Releve)) LIKE '[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]' THEN TRY_CONVERT(DATE, LTRIM(RTRIM(r.Date_Releve)), 105) END,
                    CASE WHEN LTRIM(RTRIM(r.Date_Releve)) LIKE '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]' THEN TRY_CONVERT(DATE, LTRIM(RTRIM(r.Date_Releve)), 103) END) AS date_releve
    FROM BI04_Urbain_STG.stg.PonctualiteRaw AS r
) AS p
JOIN BI04_Urbain_OLTP.oltp.Trajet AS t ON t.code_trajet = p.code_trajet
LEFT JOIN BI04_Urbain_OLTP.oltp.Frequentation AS f ON f.code_trajet = p.code_trajet AND f.date_execution = p.date_releve
WHERE p.date_releve IS NOT NULL
UNION ALL
SELECT N'C. Intégrité', N'Convention TRJ-n -> LIG-((n-1) mod 12 + 1) respectée dans oltp.Trajet', N'60/60',
       CAST(SUM(CASE WHEN CAST(SUBSTRING(code_ligne, 5, 3) AS INT) = (CAST(SUBSTRING(code_trajet, 5, 3) AS INT) - 1) % 12 + 1 THEN 1 ELSE 0 END) AS NVARCHAR(10))
       + N'/' + CAST(COUNT(*) AS NVARCHAR(10))
FROM BI04_Urbain_OLTP.oltp.Trajet
UNION ALL
SELECT N'C. Intégrité', N'Volume oltp.Frequentation (60 trajets x 181 jours)', N'10860', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_OLTP.oltp.Frequentation
UNION ALL
SELECT N'C. Intégrité', N'Jours dans dw.DimDate (hors membre -1)', N'181', CAST(COUNT(*) AS NVARCHAR(60)) FROM dw.DimDate WHERE sk_date <> -1
UNION ALL
SELECT N'C. Intégrité', N'Tables de faits dans le schéma dw', N'2', CAST(COUNT(*) AS NVARCHAR(60))
FROM sys.tables WHERE SCHEMA_NAME(schema_id) = N'dw' AND name LIKE N'Fait%'
UNION ALL
SELECT N'C. Intégrité', N'Modules SQL contenant une jointure directe vers un fait (JOIN dw.Fait...)', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM (SELECT definition FROM BI04_Urbain_DWH.sys.sql_modules
      UNION ALL SELECT definition FROM BI04_Urbain_STG.sys.sql_modules
      UNION ALL SELECT definition FROM BI04_Urbain_ODS.sys.sql_modules
      UNION ALL SELECT definition FROM BI04_Urbain_OLTP.sys.sql_modules) AS m
WHERE m.definition LIKE N'%JOIN dw.Fait%' OR m.definition LIKE N'%JOIN BI04[_]DWH.dw.Fait%'
   OR m.definition LIKE N'%JOIN [[]dw].[[]Fait%'
UNION ALL
SELECT N'C. Intégrité', N'Doublons sur le grain (sk_trajet, sk_date) de FaitFrequentation', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM (SELECT sk_trajet, sk_date FROM dw.FaitFrequentation GROUP BY sk_trajet, sk_date HAVING COUNT(*) > 1) AS d
UNION ALL
SELECT N'C. Intégrité', N'Doublons sur bk_ref_releve de FaitPonctualite', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM (SELECT bk_ref_releve FROM dw.FaitPonctualite GROUP BY bk_ref_releve HAVING COUNT(*) > 1) AS d
UNION ALL
SELECT N'C. Intégrité', N'Lignes de faits rattachées à un membre inconnu (hors véhicule de course annulée)', N'0',
       CAST((SELECT COUNT(*) FROM dw.FaitFrequentation
             WHERE sk_date = -1 OR sk_ligne = -1 OR sk_trajet = -1 OR sk_tranche = -1 OR (sk_vehicule = -1 AND nb_trajets_realises = 1))
          + (SELECT COUNT(*) FROM dw.FaitPonctualite
             WHERE sk_date = -1 OR sk_ligne = -1 OR sk_trajet = -1 OR sk_arret = -1 OR sk_tranche = -1) AS NVARCHAR(60))
UNION ALL
SELECT N'C. Intégrité', N'Passagers OLTP = passagers FaitFrequentation', N'OK',
       CASE WHEN (SELECT SUM(CAST(ISNULL(nb_passagers, 0) AS BIGINT)) FROM BI04_Urbain_OLTP.oltp.Frequentation)
               = (SELECT SUM(CAST(nb_passagers AS BIGINT)) FROM dw.FaitFrequentation) THEN N'OK' ELSE N'KO' END
UNION ALL
SELECT N'C. Intégrité', N'Courses annulées (OLTP = fait)', N'OK',
       CASE WHEN (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Frequentation WHERE statut_execution = 'ANNULE')
               = (SELECT SUM(CAST(nb_trajets_annules AS INT)) FROM dw.FaitFrequentation) THEN N'OK' ELSE N'KO' END
UNION ALL
SELECT N'C. Intégrité', N'Ligne du fait ponctualité = ligne du trajet (DimTrajet)', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM dw.FaitPonctualite AS p
JOIN dw.DimTrajet AS t ON t.sk_trajet = p.sk_trajet
JOIN dw.DimLigne  AS l ON l.sk_ligne  = p.sk_ligne
WHERE t.code_ligne <> l.bk_code_ligne
UNION ALL
SELECT N'C. Intégrité', N'Parité KPI1 : vue bi = recalcul direct', N'OK',
       CASE WHEN (SELECT valeur FROM bi.vw_KPI_Synthese WHERE code_kpi = N'KPI1')
               = (SELECT CAST(100.0 * SUM(nb_passagers) / NULLIF(SUM(capacite_realisee), 0) AS DECIMAL(6,2)) FROM dw.FaitFrequentation)
            THEN N'OK' ELSE N'KO' END
UNION ALL
SELECT N'C. Intégrité', N'Parité KPI2 : vue bi = recalcul direct', N'OK',
       CASE WHEN (SELECT valeur FROM bi.vw_KPI_Synthese WHERE code_kpi = N'KPI2')
               = (SELECT CAST(100.0 * SUM(CAST(flag_ponctuel_5min AS INT)) / NULLIF(SUM(nb_releves), 0) AS DECIMAL(6,2)) FROM dw.FaitPonctualite)
            THEN N'OK' ELSE N'KO' END;
GO

/* ============================ D. REPRODUCTIBILITE (DEUX LOTS SSIS SUCCESSIFS)
   Pkg_00_Master.dtsx est exécuté deux fois. En fin de lot, etl.usp_Cloturer_Lot
   enregistre le volume et la somme de contrôle de 8 objets (etl.EtatLot) ; les deux
   derniers lots complets doivent être identiques, sans insertion ni mise à jour
   dans l'entrepôt au second lot. */
DECLARE @lot2 INT = (SELECT MAX(id_lot) FROM BI04_Urbain_STG.etl.ExecutionLog
                     WHERE statut = 'SUCCES' AND nb_lignes_source IS NOT NULL);
DECLARE @lot1 INT = (SELECT MAX(id_lot) FROM BI04_Urbain_STG.etl.ExecutionLog
                     WHERE statut = 'SUCCES' AND nb_lignes_source IS NOT NULL AND id_lot < @lot2);

SELECT a.objet, a.nb_lignes AS nb_lignes_lot_precedent, p.nb_lignes AS nb_lignes_dernier_lot,
       a.somme_ctrl AS somme_controle_lot_precedent, p.somme_ctrl AS somme_controle_dernier_lot,
       CASE WHEN a.nb_lignes = p.nb_lignes AND ISNULL(a.somme_ctrl, 0) = ISNULL(p.somme_ctrl, 0) THEN 'IDENTIQUE' ELSE 'DIFFERENT' END AS comparaison
FROM BI04_Urbain_STG.etl.EtatLot AS a
JOIN BI04_Urbain_STG.etl.EtatLot AS p ON p.objet = a.objet AND p.id_lot = @lot2
WHERE a.id_lot = @lot1
ORDER BY a.objet;

/* Journal des deux derniers lots complets */
SELECT id_lot, statut, moteur, commentaire, nb_lignes_source, nb_valides, nb_corrigees, nb_quarantaine, nb_rejetees, nb_chargees_fait,
       DATEDIFF(MILLISECOND, date_debut, date_fin) AS duree_ms
FROM BI04_Urbain_STG.etl.ExecutionLog
WHERE id_lot IN (@lot1, @lot2)
ORDER BY id_lot DESC;

SELECT o.etape, o.objet_cible, o.operation, o.nb_lues, o.nb_inserees, o.nb_mises_a_jour, o.nb_rejetees, o.message
FROM BI04_Urbain_STG.etl.StepLog AS o
WHERE o.id_lot = @lot2
ORDER BY o.id_etape;

INSERT INTO #controles (domaine, controle, attendu, obtenu)
SELECT N'D. Reproductibilité', N'Lots complets réussis (au moins deux exécutions)', N'2',
       CAST(CASE WHEN @lot1 IS NOT NULL THEN 2 WHEN @lot2 IS NOT NULL THEN 1 ELSE 0 END AS NVARCHAR(60))
UNION ALL
SELECT N'D. Reproductibilité', N'Objets identiques entre les deux derniers lots (8 objets)', N'8',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_STG.etl.EtatLot AS a
JOIN BI04_Urbain_STG.etl.EtatLot AS p ON p.objet = a.objet AND p.id_lot = @lot2
WHERE a.id_lot = @lot1 AND a.nb_lignes = p.nb_lignes AND ISNULL(a.somme_ctrl, 0) = ISNULL(p.somme_ctrl, 0)
UNION ALL
SELECT N'D. Reproductibilité', N'Insertions dans les dimensions et les faits au second lot', N'0',
       CAST(ISNULL(SUM(nb_inserees), 0) AS NVARCHAR(60))
FROM BI04_Urbain_STG.etl.StepLog WHERE id_lot = @lot2 AND etape IN ('Dimensions', 'Faits')
UNION ALL
SELECT N'D. Reproductibilité', N'Mises à jour des dimensions et des faits au second lot', N'0',
       CAST(ISNULL(SUM(nb_mises_a_jour), 0) AS NVARCHAR(60))
FROM BI04_Urbain_STG.etl.StepLog WHERE id_lot = @lot2 AND etape IN ('Dimensions', 'Faits')
UNION ALL
SELECT N'D. Reproductibilité', N'Étapes journalisées au dernier lot (8 vers ODS, 8 vers STG, DQ, 4 dimensions, 2 faits)', N'23',
       CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.etl.StepLog WHERE id_lot = @lot2
UNION ALL
SELECT N'D. Reproductibilité', N'Compteurs DQ identiques entre les deux lots (87/5/6/2)', N'OK',
       CASE WHEN EXISTS (SELECT 1 FROM BI04_Urbain_STG.etl.ExecutionLog AS e1 JOIN BI04_Urbain_STG.etl.ExecutionLog AS e2 ON e2.id_lot = @lot2
                         WHERE e1.id_lot = @lot1
                           AND e1.nb_valides = e2.nb_valides AND e1.nb_corrigees = e2.nb_corrigees
                           AND e1.nb_quarantaine = e2.nb_quarantaine AND e1.nb_rejetees = e2.nb_rejetees
                           AND e2.nb_valides = 87 AND e2.nb_corrigees = 5 AND e2.nb_quarantaine = 6 AND e2.nb_rejetees = 2)
            THEN N'OK' ELSE N'KO' END
UNION ALL
SELECT N'D. Reproductibilité', N'Anomalies journalisées au second lot', N'13',
       CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_STG.etl.AnomalieLog WHERE id_lot = @lot2;
GO

/* ================== E. SEPARATION ET ENCHAINEMENT DES 4 BASES (OLTP -> ODS -> STG -> DWH) */
DECLARE @lot_ods INT = (SELECT MAX(id_lot) FROM BI04_Urbain_ODS.ods.LotExtraction);

SELECT v.ordre, v.base, v.schemas_projet, v.role_base, v.nb_tables
FROM (VALUES
    (1, N'BI04_Urbain_OLTP', N'oltp',     N'Source opérationnelle',            (SELECT COUNT(*) FROM BI04_Urbain_OLTP.sys.tables)),
    (2, N'BI04_Urbain_ODS',  N'ods',      N'Copie consolidée et historisée',   (SELECT COUNT(*) FROM BI04_Urbain_ODS.sys.tables)),
    (3, N'BI04_Urbain_STG',  N'stg, etl', N'Staging transitoire et journaux',  (SELECT COUNT(*) FROM BI04_Urbain_STG.sys.tables)),
    (4, N'BI04_Urbain_DWH',  N'dw, bi',   N'Entrepôt et restitution',          (SELECT COUNT(*) FROM BI04_Urbain_DWH.sys.tables))
) AS v (ordre, base, schemas_projet, role_base, nb_tables)
ORDER BY v.ordre;

/* Historique de l'ODS : une image complète par lot, jamais vidée par l'ETL */
SELECT l.id_lot, l.date_fin, l.nb_lignes_oltp, l.nb_lignes_csv
FROM BI04_Urbain_ODS.ods.LotExtraction AS l
ORDER BY l.id_lot DESC;

INSERT INTO #controles (domaine, controle, attendu, obtenu)
SELECT N'E. Quatre bases', N'Bases présentes : OLTP, ODS, STG, DWH', N'4',
       CAST(COUNT(*) AS NVARCHAR(60)) FROM sys.databases
WHERE name IN (N'BI04_Urbain_OLTP', N'BI04_Urbain_ODS', N'BI04_Urbain_STG', N'BI04_Urbain_DWH')
UNION ALL
SELECT N'E. Quatre bases', N'Tables de staging ou de journal présentes dans la base ODS', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_ODS.sys.tables AS t JOIN BI04_Urbain_ODS.sys.schemas AS s ON s.schema_id = t.schema_id WHERE s.name <> N'ods'
UNION ALL
SELECT N'E. Quatre bases', N'OLTP = ODS : tables identiques (volumes et valeurs, lot courant)', N'7',
       CAST(SUM(x.ok) AS NVARCHAR(60))
FROM
(
    SELECT CASE WHEN NOT EXISTS (SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_OLTP.oltp.Ligne EXCEPT SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods EXCEPT SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_OLTP.oltp.Ligne)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Ligne) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_OLTP.oltp.Arret EXCEPT SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods EXCEPT SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_OLTP.oltp.Arret)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Arret) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_OLTP.oltp.TypeVehicule EXCEPT SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods EXCEPT SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_OLTP.oltp.TypeVehicule)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.TypeVehicule) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_OLTP.oltp.Vehicule EXCEPT SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods EXCEPT SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_OLTP.oltp.Vehicule)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Vehicule) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_OLTP.oltp.Trajet EXCEPT SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods EXCEPT SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_OLTP.oltp.Trajet)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Trajet) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_OLTP.oltp.HorairePlanifie EXCEPT SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods EXCEPT SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_OLTP.oltp.HorairePlanifie)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.HorairePlanifie) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_OLTP.oltp.Frequentation EXCEPT SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods)
                 AND NOT EXISTS (SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods EXCEPT SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_OLTP.oltp.Frequentation)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_OLTP.oltp.Frequentation) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
) AS x
UNION ALL
SELECT N'E. Quatre bases', N'Relevés bruts dans ods.PonctualiteExterne (lot courant)', N'100',
       CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @lot_ods
UNION ALL
SELECT N'E. Quatre bases', N'ODS historisé : chaque lot complet conserve 11 189 lignes OLTP et 100 relevés', N'0',
       CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_ODS.ods.LotExtraction WHERE nb_lignes_oltp <> 11189 OR nb_lignes_csv <> 100
UNION ALL
SELECT N'E. Quatre bases', N'Lots conservés dans l''ODS = lots réussis dans etl.ExecutionLog', N'OK',
       CASE WHEN (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.LotExtraction AS o
                  JOIN BI04_Urbain_STG.etl.ExecutionLog AS e ON e.id_lot = o.id_lot AND e.statut = 'SUCCES' AND e.nb_lignes_source IS NOT NULL)
               >= (SELECT COUNT(*) FROM BI04_Urbain_STG.etl.ExecutionLog AS e
                   WHERE e.statut = 'SUCCES' AND e.nb_lignes_source IS NOT NULL
                     AND EXISTS (SELECT 1 FROM BI04_Urbain_STG.etl.StepLog AS s WHERE s.id_lot = e.id_lot AND s.etape = 'Sources vers ODS'))
            THEN N'OK' ELSE N'KO' END
UNION ALL
SELECT N'E. Quatre bases', N'ODS = STG : 7 tables identiques (lot courant)', N'7',
       CAST(SUM(x.ok) AS NVARCHAR(60))
FROM
(
    SELECT CASE WHEN NOT EXISTS (SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods EXCEPT SELECT code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active FROM BI04_Urbain_STG.stg.Ligne)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.Ligne) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Ligne WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods EXCEPT SELECT code_arret, nom_arret, zone_tarifaire, type_arret FROM BI04_Urbain_STG.stg.Arret)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.Arret) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Arret WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods EXCEPT SELECT code_type, libelle_type, capacite_totale, places_assises FROM BI04_Urbain_STG.stg.TypeVehicule)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.TypeVehicule) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.TypeVehicule WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods EXCEPT SELECT code_vehicule, code_type, energie, annee_mise_service, statut_parc FROM BI04_Urbain_STG.stg.Vehicule)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.Vehicule) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Vehicule WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods EXCEPT SELECT code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif FROM BI04_Urbain_STG.stg.Trajet)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.Trajet) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Trajet WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods EXCEPT SELECT id_horaire, code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle FROM BI04_Urbain_STG.stg.HorairePlanifie)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.HorairePlanifie) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.HorairePlanifie WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
    UNION ALL
    SELECT CASE WHEN NOT EXISTS (SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods EXCEPT SELECT id_frequentation, code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation FROM BI04_Urbain_STG.stg.Frequentation)
                 AND (SELECT COUNT(*) FROM BI04_Urbain_STG.stg.Frequentation) = (SELECT COUNT(*) FROM BI04_Urbain_ODS.ods.Frequentation WHERE id_lot = @lot_ods) THEN 1 ELSE 0 END AS ok
) AS x
UNION ALL
SELECT N'E. Quatre bases', N'ODS = STG : relevés bruts différents', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM (SELECT num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @lot_ods
      EXCEPT SELECT num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes FROM BI04_Urbain_STG.stg.PonctualiteRaw) AS d
UNION ALL
SELECT N'E. Quatre bases', N'Modules qui écrivent dans l''entrepôt en lisant directement OLTP ou ODS', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_STG.sys.sql_modules AS m
WHERE m.definition LIKE N'%MERGE BI04[_]Urbain[_]DWH.%'
  AND (m.definition LIKE N'%BI04[_]Urbain[_]OLTP.%' OR m.definition LIKE N'%BI04[_]Urbain[_]ODS.%')
UNION ALL
SELECT N'E. Quatre bases', N'Vues et procédures de l''entrepôt qui lisent OLTP ou ODS', N'0',
       CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_DWH.sys.sql_modules AS m
WHERE m.definition LIKE N'%BI04[_]Urbain[_]OLTP%' OR m.definition LIKE N'%BI04[_]Urbain[_]ODS%';
GO

/* ===================================================== F. RECAPITULATIF FINAL */
SELECT id_controle, domaine, controle, attendu, obtenu, resultat
FROM #controles
ORDER BY id_controle;

SELECT COUNT(*) AS nb_controles,
       SUM(CASE WHEN resultat = 'OK' THEN 1 ELSE 0 END) AS nb_ok,
       SUM(CASE WHEN resultat = 'KO' THEN 1 ELSE 0 END) AS nb_ko
FROM #controles;

IF EXISTS (SELECT 1 FROM #controles WHERE resultat = 'KO')
    THROW 50099, N'Au moins un contrôle de qualité ou de reproductibilité est KO : voir le tableau récapitulatif.', 1;
ELSE
    PRINT N'Tous les contrôles sont OK.';
GO
