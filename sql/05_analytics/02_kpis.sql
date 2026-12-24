/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/05_analytics/02_kpis.sql
   Base    : BI04_Urbain_DWH
   Rôle    : calcul des 4 KPI (formule, unité, cible, limite) + sensibilité HR-HP.
   -----------------------------------------------------------------------------
   KPI 1  Taux d'occupation moyen pondéré (%)
          = 100 x SUM(nb_passagers) / SUM(capacite_realisee), courses réalisées.
          Cible : entre 60 % et 85 % (au-delà de 85 %, inconfort ; en deçà de 60 %,
          offre surdimensionnée). Limite : charge simulée (OLTP), capacité
          places debout incluses.
   KPI 2  Taux de ponctualité à 5 min (%)
          = 100 x SUM(flag_ponctuel_5min) / SUM(nb_releves).
          Sensibilité : seuil 10 min ; et calcul sur l'écart HR-HP.
          Cible : >= 80 %. Limite : n = 92 relevés, un seul point de contrôle par ligne.
   KPI 3  Retard moyen déclaré (min) + médiane, P90, écart avec HR-HP.
          Cible : moyenne <= 5 min et P90 <= 10 min.
          Limite : Retard_Minutes et HR-HP divergent sur 88 relevés sur 92.
   KPI 4  Indice de priorité d'ajustement par ligne (/100)
          = 100 x (0,30 charge + 0,20 courses >= 85 % + 0,30 relevés > 5 min
                   + 0,20 retard moyen), chaque composante normalisée min-max.
          Cible : < 40 pour toutes les lignes ; >= 60 => ajustement prioritaire.
          Limite : indice relatif (classement entre lignes), pondérations à valider
          avec l'exploitant.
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

/* ------------------------------------------------- KPI 1 : taux d'occupation */
SELECT
    N'KPI1'                                                                              AS code_kpi,
    N'Taux d''occupation moyen pondéré'                                                  AS kpi,
    SUM(f.nb_trajets_realises)                                                           AS nb_courses_realisees,
    SUM(f.nb_passagers)                                                                  AS nb_passagers,
    SUM(f.capacite_realisee)                                                             AS capacite_offerte,
    CAST(100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0) AS DECIMAL(6,2)) AS valeur_pct,
    N'60 % à 85 %'                                                                       AS cible
FROM dw.FaitFrequentation AS f;
GO

/* --------------------------------------------- KPI 2 : taux de ponctualité 5 min */
SELECT
    N'KPI2'                                                                                         AS code_kpi,
    N'Taux de ponctualité à 5 min'                                                                  AS kpi,
    SUM(p.nb_releves)                                                                               AS nb_releves,
    CAST(100.0 * SUM(CAST(p.flag_ponctuel_5min  AS INT)) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS ponctualite_5min_pct,
    CAST(100.0 * SUM(CAST(p.flag_ponctuel_10min AS INT)) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS sensibilite_10min_pct,
    CAST(100.0 * SUM(CAST(p.flag_ponctuel_15min AS INT)) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS sensibilite_15min_pct,
    CAST(100.0 * SUM(CASE WHEN p.ecart_horaire_calcule_min <= 5  THEN 1 ELSE 0 END) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS ponctualite_5min_hrhp_pct,
    CAST(100.0 * SUM(CASE WHEN p.ecart_horaire_calcule_min <= 10 THEN 1 ELSE 0 END) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS ponctualite_10min_hrhp_pct,
    N'>= 80 %'                                                                                      AS cible
FROM dw.FaitPonctualite AS p;
GO

/* ------------------------------------------------- KPI 3 : retard moyen déclaré */
;WITH r AS
(
    SELECT p.retard_declare_min, p.ecart_horaire_calcule_min,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER () AS mediane,
           PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER () AS p90
    FROM dw.FaitPonctualite AS p
)
SELECT
    N'KPI3'                                                                     AS code_kpi,
    N'Retard moyen déclaré'                                                     AS kpi,
    COUNT(*)                                                                    AS nb_releves,
    CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2))                         AS retard_moyen_min,
    CAST(MAX(mediane) AS DECIMAL(6,2))                                          AS retard_median_min,
    CAST(MAX(p90) AS DECIMAL(6,2))                                              AS retard_p90_min,
    CAST(AVG(1.0 * ecart_horaire_calcule_min) AS DECIMAL(6,2))                  AS ecart_hr_hp_moyen_min,
    CAST(AVG(1.0 * (retard_declare_min - ecart_horaire_calcule_min)) AS DECIMAL(6,2)) AS difference_moyenne_min,
    SUM(CASE WHEN retard_declare_min = ecart_horaire_calcule_min THEN 1 ELSE 0 END)  AS nb_concordants,
    SUM(CASE WHEN retard_declare_min <> ecart_horaire_calcule_min THEN 1 ELSE 0 END) AS nb_divergents,
    N'moyenne <= 5 min ; P90 <= 10 min'                                         AS cible
FROM r;
GO

/* ------------------------------------- KPI 4 : indice de priorité d'ajustement */
;WITH freq AS
(
    SELECT f.sk_ligne,
           100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0)                     AS taux_charge,
           100.0 * SUM(CAST(f.flag_surcharge_85 AS INT)) / NULLIF(SUM(f.nb_trajets_realises), 0) AS pct_courses_85
    FROM dw.FaitFrequentation AS f
    GROUP BY f.sk_ligne
),
ponct AS
(
    SELECT p.sk_ligne,
           100.0 * SUM(CASE WHEN p.retard_declare_min > 5 THEN 1 ELSE 0 END) / COUNT(*)        AS pct_sup5,
           AVG(1.0 * p.retard_declare_min)                                                     AS retard_moyen,
           100.0 * SUM(CASE WHEN p.ecart_horaire_calcule_min > 5 THEN 1 ELSE 0 END) / COUNT(*) AS pct_sup5_hrhp,
           AVG(1.0 * p.ecart_horaire_calcule_min)                                              AS ecart_moyen
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_ligne
),
normalise AS
(
    SELECT l.bk_code_ligne AS code_ligne,
        ISNULL((fr.taux_charge    - MIN(fr.taux_charge)    OVER ()) / NULLIF(MAX(fr.taux_charge)    OVER () - MIN(fr.taux_charge)    OVER (), 0), 0) AS n_charge,
        ISNULL((fr.pct_courses_85 - MIN(fr.pct_courses_85) OVER ()) / NULLIF(MAX(fr.pct_courses_85) OVER () - MIN(fr.pct_courses_85) OVER (), 0), 0) AS n_c85,
        ISNULL((po.pct_sup5       - MIN(po.pct_sup5)       OVER ()) / NULLIF(MAX(po.pct_sup5)       OVER () - MIN(po.pct_sup5)       OVER (), 0), 0) AS n_sup5,
        ISNULL((po.retard_moyen   - MIN(po.retard_moyen)   OVER ()) / NULLIF(MAX(po.retard_moyen)   OVER () - MIN(po.retard_moyen)   OVER (), 0), 0) AS n_retard,
        ISNULL((po.pct_sup5_hrhp  - MIN(po.pct_sup5_hrhp)  OVER ()) / NULLIF(MAX(po.pct_sup5_hrhp)  OVER () - MIN(po.pct_sup5_hrhp)  OVER (), 0), 0) AS n_sup5_hrhp,
        ISNULL((po.ecart_moyen    - MIN(po.ecart_moyen)    OVER ()) / NULLIF(MAX(po.ecart_moyen)    OVER () - MIN(po.ecart_moyen)    OVER (), 0), 0) AS n_ecart
    FROM dw.DimLigne AS l
    JOIN freq  AS fr ON fr.sk_ligne = l.sk_ligne
    JOIN ponct AS po ON po.sk_ligne = l.sk_ligne
)
SELECT
    N'KPI4'                                                                                              AS code_kpi,
    code_ligne,
    CAST(100.0 * (0.30 * n_charge + 0.20 * n_c85 + 0.30 * n_sup5      + 0.20 * n_retard) AS DECIMAL(6,2)) AS indice_priorite,
    CAST(100.0 * (0.30 * n_charge + 0.20 * n_c85 + 0.30 * n_sup5_hrhp + 0.20 * n_ecart)  AS DECIMAL(6,2)) AS indice_priorite_hrhp,
    CASE WHEN 100.0 * (0.30 * n_charge + 0.20 * n_c85 + 0.30 * n_sup5 + 0.20 * n_retard) >= 60 THEN N'Prioritaire'
         WHEN 100.0 * (0.30 * n_charge + 0.20 * n_c85 + 0.30 * n_sup5 + 0.20 * n_retard) >= 40 THEN N'À surveiller'
         ELSE N'Satisfaisant' END                                                                        AS classe_priorite,
    N'< 40 / 100'                                                                                        AS cible
FROM normalise
ORDER BY indice_priorite DESC, code_ligne;
GO
/* La synthèse des 4 KPI (valeur, cible, statut) est exposée par bi.vw_KPI_Synthese
   (03_bi_views.sql) pour le tableau de bord. */
