/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/05_analytics/03_bi_views.sql
   Base    : BI04_Urbain_DWH
   Rôle    : vues de restitution (schéma bi) alimentant le tableau de bord Excel
             et les exports CSV de dashboard/exports/.
             Chaque vue reprend exactement la logique de la requête ou du KPI
             correspondant (01_analytical_queries.sql, 02_kpis.sql) ; le contrôle
             05_controles_et_bilan vérifie cette parité.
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

/* ------------------------------------------------------------------ Q1 */
CREATE OR ALTER VIEW bi.vw_Q1_Frequentation_Ligne_Mois
AS
WITH agg AS
(
    SELECT
        l.bk_code_ligne AS code_ligne, l.nom_ligne, d.num_mois, d.nom_mois,
        SUM(f.nb_passagers) AS nb_passagers, SUM(f.nb_trajets_realises) AS nb_courses_realisees,
        GROUPING(l.bk_code_ligne) AS g_ligne, GROUPING(d.num_mois) AS g_mois
    FROM dw.FaitFrequentation AS f
    JOIN dw.DimLigne AS l ON l.sk_ligne = f.sk_ligne
    JOIN dw.DimDate  AS d ON d.sk_date  = f.sk_date
    GROUP BY GROUPING SETS
    (
        ROLLUP ((l.bk_code_ligne, l.nom_ligne), (d.num_mois, d.nom_mois)),
        (d.num_mois, d.nom_mois)
    )
)
SELECT
    g_ligne AS niveau_total_reseau,
    g_mois  AS niveau_total_periode,
    CASE WHEN g_ligne = 1 THEN N'RÉSEAU' ELSE code_ligne END        AS code_ligne,
    CASE WHEN g_ligne = 1 THEN N'Toutes lignes' ELSE nom_ligne END AS nom_ligne,
    CASE WHEN g_mois = 1 THEN N'Total S1 2026' ELSE nom_mois END   AS periode,
    CASE WHEN g_mois = 1 THEN 99 ELSE num_mois END                 AS num_mois,
    nb_passagers,
    nb_courses_realisees,
    CAST(1.0 * nb_passagers / NULLIF(nb_courses_realisees, 0) AS DECIMAL(8,2)) AS passagers_moyens_par_course,
    CASE WHEN g_mois = 0 THEN LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois) END
        AS nb_passagers_mois_precedent,
    CASE WHEN g_mois = 0 THEN
        CAST(100.0 * (nb_passagers - LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois))
             / NULLIF(LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois), 0) AS DECIMAL(7,2))
    END AS variation_mensuelle_pct
FROM agg;
GO

CREATE OR ALTER VIEW bi.vw_Q1b_Frequentation_Type_Jour
AS
SELECT
    l.bk_code_ligne AS code_ligne,
    d.type_jour,
    SUM(f.nb_trajets_realises) AS nb_courses_realisees,
    SUM(f.nb_passagers)        AS nb_passagers,
    CAST(1.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.nb_trajets_realises), 0) AS DECIMAL(8,2)) AS passagers_moyens_par_course,
    CAST(100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0) AS DECIMAL(6,2))  AS taux_occupation_pct
FROM dw.FaitFrequentation AS f
JOIN dw.DimLigne AS l ON l.sk_ligne = f.sk_ligne
JOIN dw.DimDate  AS d ON d.sk_date  = f.sk_date
GROUP BY l.bk_code_ligne, d.type_jour;
GO

/* ------------------------------------------------------------------ Q2 */
CREATE OR ALTER VIEW bi.vw_Q2_Charge_Ligne
AS
WITH agg AS
(
    SELECT
        l.bk_code_ligne AS code_ligne, l.nom_ligne, l.categorie_ligne,
        SUM(f.nb_trajets_realises) AS nb_courses_realisees,
        SUM(f.nb_trajets_annules)  AS nb_courses_annulees,
        SUM(f.nb_passagers)        AS nb_passagers,
        SUM(f.capacite_realisee)   AS capacite_offerte,
        SUM(CAST(f.flag_surcharge_85 AS INT))  AS nb_courses_85,
        SUM(CAST(f.flag_surcharge_100 AS INT)) AS nb_courses_100,
        SUM(CASE WHEN d.type_jour = N'Ouvrable' THEN f.nb_passagers ELSE 0 END)      AS pax_ouvrables,
        SUM(CASE WHEN d.type_jour = N'Ouvrable' THEN f.capacite_realisee ELSE 0 END) AS cap_ouvrables
    FROM dw.FaitFrequentation AS f
    JOIN dw.DimLigne AS l ON l.sk_ligne = f.sk_ligne
    JOIN dw.DimDate  AS d ON d.sk_date  = f.sk_date
    GROUP BY l.bk_code_ligne, l.nom_ligne, l.categorie_ligne
)
SELECT
    RANK() OVER (ORDER BY 1.0 * nb_passagers / NULLIF(capacite_offerte, 0) DESC) AS rang_charge,
    code_ligne, nom_ligne, categorie_ligne, nb_courses_realisees, nb_courses_annulees, nb_passagers, capacite_offerte,
    CAST(1.0 * nb_passagers / NULLIF(nb_courses_realisees, 0) AS DECIMAL(8,2))     AS passagers_moyens_par_course,
    CAST(100.0 * nb_passagers / NULLIF(capacite_offerte, 0) AS DECIMAL(6,2))       AS taux_charge_pondere_pct,
    CAST(100.0 * pax_ouvrables / NULLIF(cap_ouvrables, 0) AS DECIMAL(6,2))         AS taux_charge_jours_ouvrables_pct,
    CAST(100.0 * nb_courses_85 / NULLIF(nb_courses_realisees, 0) AS DECIMAL(6,2))  AS pct_courses_charge_85,
    CAST(100.0 * nb_courses_100 / NULLIF(nb_courses_realisees, 0) AS DECIMAL(6,2)) AS pct_courses_charge_100
FROM agg;
GO

/* ------------------------------------------------------------------ Q3 */
CREATE OR ALTER VIEW bi.vw_Q3_Retards_Ligne_Tranche
AS
WITH base AS
(
    SELECT
        l.bk_code_ligne AS code_ligne, th.code_tranche, th.libelle_tranche, th.periode,
        p.retard_declare_min, p.ecart_horaire_calcule_min, p.flag_incoherence_retard_horaire,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY l.bk_code_ligne, th.code_tranche) AS mediane_retard,
        PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY l.bk_code_ligne, th.code_tranche) AS p90_retard
    FROM dw.FaitPonctualite AS p
    JOIN dw.DimLigne AS l ON l.sk_ligne = p.sk_ligne
    JOIN dw.DimTrancheHoraire AS th ON th.sk_tranche = p.sk_tranche
)
SELECT
    code_ligne, code_tranche, libelle_tranche, periode,
    COUNT(*)                                                                                   AS nb_releves,
    CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2))                                        AS retard_moyen_min,
    CAST(MAX(mediane_retard) AS DECIMAL(6,2))                                                  AS retard_median_min,
    CAST(MAX(p90_retard) AS DECIMAL(6,2))                                                      AS retard_p90_min,
    MIN(retard_declare_min)                                                                    AS retard_min,
    MAX(retard_declare_min)                                                                    AS retard_max,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 5  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_5min,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 10 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_10min,
    CAST(AVG(1.0 * ecart_horaire_calcule_min) AS DECIMAL(6,2))                                 AS ecart_hr_hp_moyen_min,
    SUM(CAST(flag_incoherence_retard_horaire AS INT))                                          AS nb_incoherences_retard_horaire
FROM base
GROUP BY code_ligne, code_tranche, libelle_tranche, periode;
GO

CREATE OR ALTER VIEW bi.vw_Q3b_Retards_Tranche
AS
WITH base AS
(
    SELECT
        th.code_tranche, th.libelle_tranche, th.periode, th.ordre_affichage,
        p.retard_declare_min, p.ecart_horaire_calcule_min,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY th.code_tranche) AS mediane_retard,
        PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY th.code_tranche) AS p90_retard
    FROM dw.FaitPonctualite AS p
    JOIN dw.DimTrancheHoraire AS th ON th.sk_tranche = p.sk_tranche
)
SELECT
    ordre_affichage, code_tranche, libelle_tranche, periode,
    COUNT(*)                                                                                   AS nb_releves,
    CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2))                                        AS retard_moyen_min,
    CAST(MAX(mediane_retard) AS DECIMAL(6,2))                                                  AS retard_median_min,
    CAST(MAX(p90_retard) AS DECIMAL(6,2))                                                      AS retard_p90_min,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 5  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_5min,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 10 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_10min,
    CAST(AVG(1.0 * ecart_horaire_calcule_min) AS DECIMAL(6,2))                                 AS ecart_hr_hp_moyen_min
FROM base
GROUP BY code_tranche, libelle_tranche, periode, ordre_affichage;
GO

/* ------------------------------------------------------------------ Q4 */
CREATE OR ALTER VIEW bi.vw_Q4_Paires_Course
AS
WITH freq AS
(
    SELECT f.sk_trajet, f.sk_date, SUM(f.nb_passagers) AS nb_passagers, SUM(f.capacite_realisee) AS capacite_realisee
    FROM dw.FaitFrequentation AS f
    WHERE f.nb_trajets_realises = 1
    GROUP BY f.sk_trajet, f.sk_date
),
ponct AS
(
    SELECT p.sk_trajet, p.sk_date, SUM(p.nb_releves) AS nb_releves,
           AVG(1.0 * p.retard_declare_min) AS retard_declare_min, AVG(1.0 * p.ecart_horaire_calcule_min) AS ecart_hr_hp_min
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_trajet, p.sk_date
)
SELECT
    t.bk_code_trajet AS code_trajet,
    t.code_ligne,
    d.date_complete  AS date_course,
    po.nb_releves,
    fr.nb_passagers,
    fr.capacite_realisee,
    CAST(100.0 * fr.nb_passagers / NULLIF(fr.capacite_realisee, 0) AS DECIMAL(6,2)) AS taux_occupation_pct,
    CAST(po.retard_declare_min AS DECIMAL(6,2)) AS retard_declare_min,
    CAST(po.ecart_hr_hp_min AS DECIMAL(6,2))    AS ecart_hr_hp_min
FROM ponct AS po
JOIN freq AS fr ON fr.sk_trajet = po.sk_trajet AND fr.sk_date = po.sk_date
JOIN dw.DimTrajet AS t ON t.sk_trajet = po.sk_trajet
JOIN dw.DimDate   AS d ON d.sk_date   = po.sk_date;
GO

CREATE OR ALTER VIEW bi.vw_Q4_Correlation
AS
WITH freq AS
(
    SELECT f.sk_trajet, f.sk_date, SUM(f.nb_passagers) AS nb_passagers, SUM(f.capacite_realisee) AS capacite_realisee
    FROM dw.FaitFrequentation AS f
    WHERE f.nb_trajets_realises = 1
    GROUP BY f.sk_trajet, f.sk_date
),
ponct AS
(
    SELECT p.sk_trajet, p.sk_date, SUM(p.nb_releves) AS nb_releves,
           AVG(1.0 * p.retard_declare_min) AS retard_declare_min, AVG(1.0 * p.ecart_horaire_calcule_min) AS ecart_hr_hp_min
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_trajet, p.sk_date
),
paires AS
(
    SELECT CAST(100.0 * fr.nb_passagers / NULLIF(fr.capacite_realisee, 0) AS FLOAT) AS x_taux_occupation,
           CAST(fr.nb_passagers AS FLOAT) AS x_passagers,
           CAST(po.retard_declare_min AS FLOAT) AS y_retard,
           CAST(po.ecart_hr_hp_min AS FLOAT) AS y_ecart
    FROM ponct AS po
    JOIN freq AS fr ON fr.sk_trajet = po.sk_trajet AND fr.sk_date = po.sk_date
),
sommes AS
(
    SELECT COUNT(*) AS n,
           SUM(x_taux_occupation) AS sx, SUM(x_taux_occupation * x_taux_occupation) AS sxx,
           SUM(x_passagers) AS sp, SUM(x_passagers * x_passagers) AS spp,
           SUM(y_retard) AS sy, SUM(y_retard * y_retard) AS syy,
           SUM(y_ecart) AS se, SUM(y_ecart * y_ecart) AS see,
           SUM(x_taux_occupation * y_retard) AS sxy, SUM(x_passagers * y_retard) AS spy, SUM(x_taux_occupation * y_ecart) AS sxe
    FROM paires
),
ligne_freq AS
(
    SELECT f.sk_ligne, 100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0) AS taux_occupation
    FROM dw.FaitFrequentation AS f
    GROUP BY f.sk_ligne
),
ligne_ponct AS
(
    SELECT p.sk_ligne, AVG(1.0 * p.retard_declare_min) AS retard_moyen
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_ligne
),
ligne_paires AS
(
    SELECT CAST(lf.taux_occupation AS FLOAT) AS x, CAST(lp.retard_moyen AS FLOAT) AS y
    FROM dw.DimLigne AS l
    JOIN ligne_freq  AS lf ON lf.sk_ligne = l.sk_ligne
    JOIN ligne_ponct AS lp ON lp.sk_ligne = l.sk_ligne
),
ligne_sommes AS
(
    SELECT COUNT(*) AS n, SUM(x) AS sx, SUM(x * x) AS sxx, SUM(y) AS sy, SUM(y * y) AS syy, SUM(x * y) AS sxy
    FROM ligne_paires
),
resultats AS
(
    SELECT v.ordre, v.niveau_analyse, v.variable_x, v.variable_y, s.n, v.r
    FROM sommes AS s
    CROSS APPLY
    (
        VALUES
        (1, N'Course (trajet x date)', N'Taux d''occupation de la course (%)', N'Retard déclaré (min)',
            (s.n * s.sxy - s.sx * s.sy) / NULLIF(SQRT((s.n * s.sxx - POWER(s.sx, 2)) * (s.n * s.syy - POWER(s.sy, 2))), 0)),
        (2, N'Course (trajet x date)', N'Nombre de passagers de la course', N'Retard déclaré (min)',
            (s.n * s.spy - s.sp * s.sy) / NULLIF(SQRT((s.n * s.spp - POWER(s.sp, 2)) * (s.n * s.syy - POWER(s.sy, 2))), 0)),
        (3, N'Course (trajet x date)', N'Taux d''occupation de la course (%)', N'Écart HR-HP (min)',
            (s.n * s.sxe - s.sx * s.se) / NULLIF(SQRT((s.n * s.sxx - POWER(s.sx, 2)) * (s.n * s.see - POWER(s.se, 2))), 0))
    ) AS v (ordre, niveau_analyse, variable_x, variable_y, r)
    UNION ALL
    SELECT 4, N'Ligne', N'Taux d''occupation pondéré de la ligne (%)', N'Retard moyen déclaré de la ligne (min)', ls.n,
           (ls.n * ls.sxy - ls.sx * ls.sy) / NULLIF(SQRT((ls.n * ls.sxx - POWER(ls.sx, 2)) * (ls.n * ls.syy - POWER(ls.sy, 2))), 0)
    FROM ligne_sommes AS ls
)
SELECT
    ordre, niveau_analyse, variable_x, variable_y, n AS taille_echantillon_n,
    CAST(r AS DECIMAL(6,4)) AS coefficient_pearson_r,
    CASE WHEN r IS NULL THEN N'Non défini (variance nulle de Y)'
         WHEN ABS(r) < 0.1 THEN N'Négligeable'
         WHEN ABS(r) < 0.3 THEN N'Faible'
         WHEN ABS(r) < 0.5 THEN N'Modérée'
         ELSE N'Forte' END AS intensite_lien
FROM resultats;
GO

CREATE OR ALTER VIEW bi.vw_Q4_Classes_Occupation
AS
WITH freq AS
(
    SELECT f.sk_trajet, f.sk_date, SUM(f.nb_passagers) AS nb_passagers, SUM(f.capacite_realisee) AS capacite_realisee
    FROM dw.FaitFrequentation AS f
    WHERE f.nb_trajets_realises = 1
    GROUP BY f.sk_trajet, f.sk_date
),
ponct AS
(
    SELECT p.sk_trajet, p.sk_date, SUM(p.nb_releves) AS nb_releves,
           SUM(p.retard_declare_min) AS somme_retard, SUM(CASE WHEN p.retard_declare_min > 5 THEN 1 ELSE 0 END) AS nb_sup5
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_trajet, p.sk_date
),
paires AS
(
    SELECT 100.0 * fr.nb_passagers / NULLIF(fr.capacite_realisee, 0) AS taux_occupation, po.nb_releves, po.somme_retard, po.nb_sup5
    FROM ponct AS po
    JOIN freq AS fr ON fr.sk_trajet = po.sk_trajet AND fr.sk_date = po.sk_date
)
SELECT
    c.ordre_classe,
    c.classe_occupation,
    SUM(p.nb_releves)                                                              AS nb_releves,
    CAST(AVG(p.taux_occupation) AS DECIMAL(6,2))                                   AS taux_occupation_moyen_pct,
    CAST(1.0 * SUM(p.somme_retard) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS retard_moyen_min,
    CAST(100.0 * SUM(p.nb_sup5) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2))    AS pct_retard_sup_5min
FROM paires AS p
CROSS APPLY
(
    SELECT CASE WHEN p.taux_occupation < 60 THEN 1 WHEN p.taux_occupation < 85 THEN 2
                WHEN p.taux_occupation < 100 THEN 3 ELSE 4 END AS ordre_classe,
           CASE WHEN p.taux_occupation < 60 THEN N'< 60 %' WHEN p.taux_occupation < 85 THEN N'60 à 85 %'
                WHEN p.taux_occupation < 100 THEN N'85 à 100 %' ELSE N'>= 100 %' END AS classe_occupation
) AS c
GROUP BY c.ordre_classe, c.classe_occupation;
GO

/* ------------------------------------------------------------- Q5 / KPI 4 */
CREATE OR ALTER VIEW bi.vw_Q5_Priorite_Ajustement
AS
WITH freq AS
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
           COUNT(*) AS nb_releves,
           100.0 * SUM(CASE WHEN p.retard_declare_min > 5 THEN 1 ELSE 0 END) / COUNT(*)        AS pct_sup5,
           AVG(1.0 * p.retard_declare_min)                                                     AS retard_moyen,
           100.0 * SUM(CASE WHEN p.ecart_horaire_calcule_min > 5 THEN 1 ELSE 0 END) / COUNT(*) AS pct_sup5_hrhp,
           AVG(1.0 * p.ecart_horaire_calcule_min)                                              AS ecart_moyen
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_ligne
),
indicateurs AS
(
    SELECT l.bk_code_ligne AS code_ligne, l.nom_ligne, fr.taux_charge, fr.pct_courses_85,
           po.nb_releves, po.pct_sup5, po.retard_moyen, po.pct_sup5_hrhp, po.ecart_moyen
    FROM dw.DimLigne AS l
    JOIN freq  AS fr ON fr.sk_ligne = l.sk_ligne
    JOIN ponct AS po ON po.sk_ligne = l.sk_ligne
),
normalise AS
(
    SELECT i.*,
        ISNULL((i.taux_charge    - MIN(i.taux_charge)    OVER ()) / NULLIF(MAX(i.taux_charge)    OVER () - MIN(i.taux_charge)    OVER (), 0), 0) AS n_charge,
        ISNULL((i.pct_courses_85 - MIN(i.pct_courses_85) OVER ()) / NULLIF(MAX(i.pct_courses_85) OVER () - MIN(i.pct_courses_85) OVER (), 0), 0) AS n_c85,
        ISNULL((i.pct_sup5       - MIN(i.pct_sup5)       OVER ()) / NULLIF(MAX(i.pct_sup5)       OVER () - MIN(i.pct_sup5)       OVER (), 0), 0) AS n_sup5,
        ISNULL((i.retard_moyen   - MIN(i.retard_moyen)   OVER ()) / NULLIF(MAX(i.retard_moyen)   OVER () - MIN(i.retard_moyen)   OVER (), 0), 0) AS n_retard,
        ISNULL((i.pct_sup5_hrhp  - MIN(i.pct_sup5_hrhp)  OVER ()) / NULLIF(MAX(i.pct_sup5_hrhp)  OVER () - MIN(i.pct_sup5_hrhp)  OVER (), 0), 0) AS n_sup5_hrhp,
        ISNULL((i.ecart_moyen    - MIN(i.ecart_moyen)    OVER ()) / NULLIF(MAX(i.ecart_moyen)    OVER () - MIN(i.ecart_moyen)    OVER (), 0), 0) AS n_ecart
    FROM indicateurs AS i
),
score AS
(
    SELECT n.*,
           CAST(100.0 * (0.30 * n.n_charge + 0.20 * n.n_c85 + 0.30 * n.n_sup5      + 0.20 * n.n_retard) AS DECIMAL(6,2)) AS indice_priorite,
           CAST(100.0 * (0.30 * n.n_charge + 0.20 * n.n_c85 + 0.30 * n.n_sup5_hrhp + 0.20 * n.n_ecart)  AS DECIMAL(6,2)) AS indice_priorite_hrhp
    FROM normalise AS n
)
SELECT
    RANK() OVER (ORDER BY indice_priorite DESC)      AS rang_priorite,
    code_ligne,
    nom_ligne,
    CAST(taux_charge AS DECIMAL(6,2))                AS taux_charge_pondere_pct,
    CAST(pct_courses_85 AS DECIMAL(6,2))             AS pct_courses_charge_85,
    nb_releves,
    CAST(pct_sup5 AS DECIMAL(6,2))                   AS pct_retard_sup_5min,
    CAST(retard_moyen AS DECIMAL(6,2))               AS retard_moyen_min,
    indice_priorite,
    CASE WHEN indice_priorite >= 60 THEN N'Prioritaire'
         WHEN indice_priorite >= 40 THEN N'À surveiller'
         ELSE N'Satisfaisant' END                    AS classe_priorite,
    indice_priorite_hrhp,
    RANK() OVER (ORDER BY indice_priorite_hrhp DESC) AS rang_priorite_hrhp
FROM score;
GO

/* ---------------------------------------------------------------- KPI */
CREATE OR ALTER VIEW bi.vw_KPI_Synthese
AS
WITH k1 AS
(
    SELECT CAST(100.0 * SUM(nb_passagers) / NULLIF(SUM(capacite_realisee), 0) AS DECIMAL(6,2)) AS v,
           SUM(nb_trajets_realises) AS n
    FROM dw.FaitFrequentation
),
k2 AS
(
    SELECT CAST(100.0 * SUM(CAST(flag_ponctuel_5min AS INT))  / NULLIF(SUM(nb_releves), 0) AS DECIMAL(6,2)) AS v5,
           CAST(100.0 * SUM(CAST(flag_ponctuel_10min AS INT)) / NULLIF(SUM(nb_releves), 0) AS DECIMAL(6,2)) AS v10,
           CAST(100.0 * SUM(CASE WHEN ecart_horaire_calcule_min <= 5 THEN 1 ELSE 0 END) / NULLIF(SUM(nb_releves), 0) AS DECIMAL(6,2)) AS v5_hrhp,
           SUM(nb_releves) AS n
    FROM dw.FaitPonctualite
),
k3b AS
(
    SELECT retard_declare_min, ecart_horaire_calcule_min,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY retard_declare_min) OVER () AS mediane,
           PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY retard_declare_min) OVER () AS p90
    FROM dw.FaitPonctualite
),
k3 AS
(
    SELECT CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2)) AS moy,
           CAST(MAX(mediane) AS DECIMAL(6,2)) AS med,
           CAST(MAX(p90) AS DECIMAL(6,2)) AS p90,
           CAST(AVG(1.0 * ecart_horaire_calcule_min) AS DECIMAL(6,2)) AS ecart
    FROM k3b
),
k4 AS
(
    SELECT MAX(indice_priorite) AS vmax,
           SUM(CASE WHEN classe_priorite = N'Prioritaire' THEN 1 ELSE 0 END) AS nb_prio,
           SUM(CASE WHEN classe_priorite = N'À surveiller' THEN 1 ELSE 0 END) AS nb_surv
    FROM bi.vw_Q5_Priorite_Ajustement
)
SELECT N'KPI1' AS code_kpi, N'Taux d''occupation moyen pondéré' AS kpi, k1.v AS valeur, N'%' AS unite,
       N'60 % à 85 %' AS cible,
       CASE WHEN k1.v BETWEEN 60 AND 85 THEN N'Conforme' ELSE N'Hors cible' END AS statut,
       N'100 x SUM(passagers) / SUM(capacité réalisée) sur ' + CAST(k1.n AS NVARCHAR(10)) + N' courses réalisées (OLTP simulé)' AS commentaire
FROM k1
UNION ALL
SELECT N'KPI2', N'Taux de ponctualité à 5 min', k2.v5, N'%', N'>= 80 %',
       CASE WHEN k2.v5 >= 80 THEN N'Conforme' ELSE N'Hors cible' END,
       N'Sur n = ' + CAST(k2.n AS NVARCHAR(10)) + N' relevés ; sensibilité 10 min : ' + CAST(k2.v10 AS NVARCHAR(10))
       + N' % ; calcul sur HR-HP à 5 min : ' + CAST(k2.v5_hrhp AS NVARCHAR(10)) + N' %'
FROM k2
UNION ALL
SELECT N'KPI3', N'Retard moyen déclaré', k3.moy, N'min', N'<= 5 min (P90 <= 10 min)',
       CASE WHEN k3.moy <= 5 AND k3.p90 <= 10 THEN N'Conforme' ELSE N'Hors cible' END,
       N'Médiane ' + CAST(k3.med AS NVARCHAR(10)) + N' min ; P90 ' + CAST(k3.p90 AS NVARCHAR(10))
       + N' min ; écart HR-HP moyen ' + CAST(k3.ecart AS NVARCHAR(10)) + N' min'
FROM k3
UNION ALL
SELECT N'KPI4', N'Indice de priorité d''ajustement (maximum par ligne)', k4.vmax, N'/100', N'< 40 pour toutes les lignes',
       CASE WHEN k4.vmax < 40 THEN N'Conforme' ELSE N'Hors cible' END,
       CAST(k4.nb_prio AS NVARCHAR(5)) + N' ligne(s) prioritaire(s), ' + CAST(k4.nb_surv AS NVARCHAR(5)) + N' à surveiller'
FROM k4;
GO

CREATE OR ALTER VIEW bi.vw_KPI_Par_Ligne
AS
WITH ponct AS
(
    SELECT l.bk_code_ligne AS code_ligne,
           p.retard_declare_min, p.flag_ponctuel_5min, p.flag_ponctuel_10min,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY l.bk_code_ligne) AS mediane,
           PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY p.retard_declare_min) OVER (PARTITION BY l.bk_code_ligne) AS p90
    FROM dw.FaitPonctualite AS p
    JOIN dw.DimLigne AS l ON l.sk_ligne = p.sk_ligne
),
ponct_agg AS
(
    SELECT code_ligne, COUNT(*) AS nb_releves,
           CAST(100.0 * SUM(CAST(flag_ponctuel_5min AS INT)) / COUNT(*) AS DECIMAL(6,2))  AS ponctualite_5min_pct,
           CAST(100.0 * SUM(CAST(flag_ponctuel_10min AS INT)) / COUNT(*) AS DECIMAL(6,2)) AS ponctualite_10min_pct,
           CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2)) AS retard_moyen_min,
           CAST(MAX(mediane) AS DECIMAL(6,2)) AS retard_median_min,
           CAST(MAX(p90) AS DECIMAL(6,2)) AS retard_p90_min
    FROM ponct
    GROUP BY code_ligne
)
SELECT q2.code_ligne, q2.nom_ligne, q2.categorie_ligne,
       q2.taux_charge_pondere_pct AS kpi1_taux_occupation_pct,
       pa.nb_releves,
       pa.ponctualite_5min_pct   AS kpi2_ponctualite_5min_pct,
       pa.ponctualite_10min_pct  AS kpi2_sensibilite_10min_pct,
       pa.retard_moyen_min       AS kpi3_retard_moyen_min,
       pa.retard_median_min      AS kpi3_retard_median_min,
       pa.retard_p90_min         AS kpi3_retard_p90_min,
       q5.indice_priorite        AS kpi4_indice_priorite,
       q5.classe_priorite,
       q5.rang_priorite,
       q5.indice_priorite_hrhp   AS kpi4_indice_priorite_hrhp
FROM bi.vw_Q2_Charge_Ligne AS q2
JOIN ponct_agg AS pa ON pa.code_ligne = q2.code_ligne
JOIN bi.vw_Q5_Priorite_Ajustement AS q5 ON q5.code_ligne = q2.code_ligne;
GO

/* -------------------------------------------------------- QUALITE DES DONNEES
   Ces 3 vues lisent aussi BI04_Urbain_STG : les relevés écartés et le journal
   des anomalies restent en zone de préparation, seuls les relevés valides ou
   corrigés entrent dans l'entrepôt. */
CREATE OR ALTER VIEW bi.vw_Bilan_Qualite
AS
SELECT x.ordre, x.decision, x.nb_releves,
       CAST(100.0 * x.nb_releves / NULLIF((SELECT COUNT(*) FROM BI04_Urbain_STG.stg.PonctualiteRaw), 0) AS DECIMAL(6,2)) AS part_pct,
       x.destination
FROM
(
    SELECT 1 AS ordre, N'VALIDE' AS decision, COUNT(*) AS nb_releves, N'dw.FaitPonctualite (inchangé)' AS destination
    FROM BI04_Urbain_STG.stg.PonctualiteClean WHERE statut_dq = 'VALIDE'
    UNION ALL
    SELECT 2, N'CORRIGE', COUNT(*), N'dw.FaitPonctualite (flag_donnee_corrigee = 1)'
    FROM BI04_Urbain_STG.stg.PonctualiteClean WHERE statut_dq = 'CORRIGE'
    UNION ALL
    SELECT 3, N'QUARANTAINE', COUNT(*), N'stg.RejetQuarantaine (à valider par le prestataire)'
    FROM BI04_Urbain_STG.stg.RejetQuarantaine WHERE decision = 'QUARANTAINE'
    UNION ALL
    SELECT 4, N'REJETE', COUNT(*), N'stg.RejetQuarantaine (exclu définitivement)'
    FROM BI04_Urbain_STG.stg.RejetQuarantaine WHERE decision = 'REJETE'
    UNION ALL
    SELECT 5, N'TOTAL', COUNT(*), N'stg.PonctualiteRaw (fichier source)'
    FROM BI04_Urbain_STG.stg.PonctualiteRaw
) AS x;
GO

CREATE OR ALTER VIEW bi.vw_Anomalies_Detail
AS
SELECT
    a.num_ligne_csv,
    a.ref_releve_brut,
    a.champ,
    a.valeur_brute,
    a.code_regle,
    r.description AS regle,
    a.decision AS decision_regle,
    COALESCE(c.statut_dq, q.decision) AS decision_finale_releve,
    a.valeur_corrigee,
    a.commentaire,
    a.id_lot
FROM BI04_Urbain_STG.etl.AnomalieLog AS a
JOIN BI04_Urbain_STG.etl.RegleQualite AS r ON r.code_regle = a.code_regle
LEFT JOIN BI04_Urbain_STG.stg.PonctualiteClean AS c ON c.num_ligne_csv = a.num_ligne_csv
LEFT JOIN BI04_Urbain_STG.stg.RejetQuarantaine AS q ON q.num_ligne_csv = a.num_ligne_csv
WHERE a.id_lot = (SELECT MAX(e.id_lot) FROM BI04_Urbain_STG.etl.ExecutionLog AS e
                  WHERE e.statut = 'SUCCES' AND e.nb_lignes_source IS NOT NULL);
GO

CREATE OR ALTER VIEW bi.vw_Coherence_Retard_Horaire
AS
WITH brut AS
(
    SELECT
        CASE WHEN LTRIM(RTRIM(Heure_Prevue)) LIKE '[0-2][0-9]:[0-5][0-9]' THEN TRY_CONVERT(TIME(0), LTRIM(RTRIM(Heure_Prevue))) END AS hp,
        CASE WHEN LTRIM(RTRIM(Heure_Reelle)) LIKE '[0-2][0-9]:[0-5][0-9]' THEN TRY_CONVERT(TIME(0), LTRIM(RTRIM(Heure_Reelle))) END AS hr,
        CASE WHEN LTRIM(RTRIM(Retard_Minutes)) <> N'' AND LTRIM(RTRIM(Retard_Minutes)) NOT LIKE N'%[^0-9]%'
             THEN CAST(LTRIM(RTRIM(Retard_Minutes)) AS INT) END AS retard
    FROM BI04_Urbain_STG.stg.PonctualiteRaw
),
brut_cmp AS
(
    SELECT CASE WHEN hp IS NULL OR hr IS NULL OR retard IS NULL THEN 'NC'
                WHEN DATEDIFF(MINUTE, hp, hr) = retard THEN 'C' ELSE 'D' END AS etat,
           CASE WHEN hp IS NOT NULL AND hr IS NOT NULL THEN DATEDIFF(MINUTE, hp, hr) END AS ecart
    FROM brut
)
SELECT 1 AS ordre, N'Fichier brut (100 relevés)' AS perimetre,
       COUNT(*) AS nb_releves,
       SUM(CASE WHEN etat = 'C' THEN 1 ELSE 0 END)  AS nb_concordants,
       SUM(CASE WHEN etat = 'D' THEN 1 ELSE 0 END)  AS nb_divergents,
       SUM(CASE WHEN etat = 'NC' THEN 1 ELSE 0 END) AS nb_non_comparables,
       (SELECT MIN(ecart) FROM brut_cmp WHERE ecart IS NOT NULL) AS ecart_hr_hp_min,
       (SELECT MAX(ecart) FROM brut_cmp WHERE ecart IS NOT NULL) AS ecart_hr_hp_max
FROM brut_cmp
UNION ALL
SELECT 2, N'Relevés chargés dans dw.FaitPonctualite',
       COUNT(*),
       SUM(CASE WHEN flag_incoherence_retard_horaire = 0 THEN 1 ELSE 0 END),
       SUM(CAST(flag_incoherence_retard_horaire AS INT)),
       0,
       MIN(ecart_horaire_calcule_min), MAX(ecart_horaire_calcule_min)
FROM dw.FaitPonctualite;
GO

SELECT name AS vue_bi FROM sys.views WHERE SCHEMA_NAME(schema_id) = N'bi' ORDER BY name;
GO
