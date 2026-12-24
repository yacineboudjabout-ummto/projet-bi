/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/05_analytics/01_analytical_queries.sql
   Base    : BI04_Urbain_DWH
   Rôle    : les 5 requêtes analytiques, une par besoin décisionnel du sujet.
     Q1  Comment évolue la fréquentation par ligne et période ?          (ROLLUP, LAG)
     Q2  Quelles lignes présentent les charges moyennes les plus fortes ? (SUM/SUM pondéré, RANK)
     Q3  Comment se répartissent les retards par ligne et tranche horaire ?
                                                     (moyenne, médiane, P90, % > 5 / > 10 min, HR-HP)
     Q4  Quels liens descriptifs entre fréquentation et ponctualité ?   (drill-across, Pearson, n)
     Q5  Quelles lignes nécessitent un ajustement des horaires ?        (score composite normalisé)
   Règles : division décimale (100.0 * ... / NULLIF(..., 0)), SUM(CAST(bit AS INT)),
            médiane et P90 par PERCENTILE_CONT, aucune jointure directe entre faits.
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

/* =============================================================================
   Q1 - Évolution de la fréquentation par ligne et par mois (S1 2026)
   Hiérarchies : Ligne -> Réseau (ROLLUP) ; Mois -> Semestre.
   Les lignes "TOTAL RÉSEAU" par mois sont obtenues par un GROUPING SETS
   complémentaire ; la variation mensuelle utilise LAG.
   ============================================================================= */
;WITH agg AS
(
    SELECT
        l.bk_code_ligne                    AS code_ligne,
        l.nom_ligne,
        d.num_mois,
        d.nom_mois,
        SUM(f.nb_passagers)                AS nb_passagers,
        SUM(f.nb_trajets_realises)         AS nb_courses_realisees,
        GROUPING(l.bk_code_ligne)          AS g_ligne,
        GROUPING(d.num_mois)               AS g_mois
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
    CASE WHEN g_ligne = 1 THEN N'RÉSEAU' ELSE code_ligne END                     AS code_ligne,
    CASE WHEN g_ligne = 1 THEN N'Toutes lignes' ELSE nom_ligne END              AS nom_ligne,
    CASE WHEN g_mois = 1 THEN N'Total S1 2026' ELSE nom_mois END                AS periode,
    CASE WHEN g_mois = 1 THEN 99 ELSE num_mois END                              AS num_mois,
    nb_passagers,
    nb_courses_realisees,
    CAST(1.0 * nb_passagers / NULLIF(nb_courses_realisees, 0) AS DECIMAL(8,2)) AS passagers_moyens_par_course,
    CASE WHEN g_mois = 0 THEN LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois) END
                                                                                AS nb_passagers_mois_precedent,
    CASE WHEN g_mois = 0 THEN
        CAST(100.0 * (nb_passagers - LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois))
             / NULLIF(LAG(nb_passagers) OVER (PARTITION BY g_ligne, g_mois, code_ligne ORDER BY num_mois), 0) AS DECIMAL(7,2))
    END                                                                         AS variation_mensuelle_pct
FROM agg
ORDER BY g_ligne, code_ligne, g_mois, num_mois;
GO

/* Q1 (complément) - Fréquentation moyenne par course selon le type de jour
   (ouvrable / week-end vendredi-samedi / férié) : effet calendaire par ligne. */
SELECT
    l.bk_code_ligne                                                                   AS code_ligne,
    d.type_jour,
    SUM(f.nb_trajets_realises)                                                        AS nb_courses_realisees,
    SUM(f.nb_passagers)                                                               AS nb_passagers,
    CAST(1.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.nb_trajets_realises), 0) AS DECIMAL(8,2)) AS passagers_moyens_par_course,
    CAST(100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0) AS DECIMAL(6,2))  AS taux_occupation_pct
FROM dw.FaitFrequentation AS f
JOIN dw.DimLigne AS l ON l.sk_ligne = f.sk_ligne
JOIN dw.DimDate  AS d ON d.sk_date  = f.sk_date
GROUP BY l.bk_code_ligne, d.type_jour
ORDER BY l.bk_code_ligne, d.type_jour;
GO

/* =============================================================================
   Q2 - Lignes présentant les charges moyennes les plus fortes
   Taux de charge pondéré = 100 x SUM(passagers) / SUM(capacité réalisée)
   (moyenne pondérée par la capacité, et non moyenne des ratios).
   ============================================================================= */
;WITH agg AS
(
    SELECT
        l.bk_code_ligne                                   AS code_ligne,
        l.nom_ligne,
        l.categorie_ligne,
        SUM(f.nb_trajets_realises)                        AS nb_courses_realisees,
        SUM(f.nb_trajets_annules)                         AS nb_courses_annulees,
        SUM(f.nb_passagers)                               AS nb_passagers,
        SUM(f.capacite_realisee)                          AS capacite_offerte,
        SUM(CAST(f.flag_surcharge_85 AS INT))             AS nb_courses_85,
        SUM(CAST(f.flag_surcharge_100 AS INT))            AS nb_courses_100,
        SUM(CASE WHEN d.type_jour = N'Ouvrable' THEN f.nb_passagers ELSE 0 END)      AS pax_ouvrables,
        SUM(CASE WHEN d.type_jour = N'Ouvrable' THEN f.capacite_realisee ELSE 0 END) AS cap_ouvrables
    FROM dw.FaitFrequentation AS f
    JOIN dw.DimLigne AS l ON l.sk_ligne = f.sk_ligne
    JOIN dw.DimDate  AS d ON d.sk_date  = f.sk_date
    GROUP BY l.bk_code_ligne, l.nom_ligne, l.categorie_ligne
)
SELECT
    RANK() OVER (ORDER BY 1.0 * nb_passagers / NULLIF(capacite_offerte, 0) DESC)          AS rang_charge,
    code_ligne,
    nom_ligne,
    categorie_ligne,
    nb_courses_realisees,
    nb_courses_annulees,
    nb_passagers,
    capacite_offerte,
    CAST(1.0 * nb_passagers / NULLIF(nb_courses_realisees, 0) AS DECIMAL(8,2))            AS passagers_moyens_par_course,
    CAST(100.0 * nb_passagers / NULLIF(capacite_offerte, 0) AS DECIMAL(6,2))              AS taux_charge_pondere_pct,
    CAST(100.0 * pax_ouvrables / NULLIF(cap_ouvrables, 0) AS DECIMAL(6,2))                AS taux_charge_jours_ouvrables_pct,
    CAST(100.0 * nb_courses_85 / NULLIF(nb_courses_realisees, 0) AS DECIMAL(6,2))         AS pct_courses_charge_85,
    CAST(100.0 * nb_courses_100 / NULLIF(nb_courses_realisees, 0) AS DECIMAL(6,2))        AS pct_courses_charge_100
FROM agg
ORDER BY rang_charge, code_ligne;
GO

/* =============================================================================
   Q3 - Répartition des retards par ligne et tranche horaire
   Mesure de référence : retard déclaré (Retard_Minutes du fichier externe).
   Comparaison : écart calculé Heure_Reelle - Heure_Prevue (HR-HP).
   Limite : chaque ligne n'est observée qu'à un seul point de contrôle et à un
   seul horaire ; ligne et tranche sont donc confondues (une tranche par ligne).
   ============================================================================= */
;WITH base AS
(
    SELECT
        l.bk_code_ligne                    AS code_ligne,
        th.code_tranche,
        th.libelle_tranche,
        th.periode,
        p.retard_declare_min,
        p.ecart_horaire_calcule_min,
        p.flag_incoherence_retard_horaire,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.retard_declare_min)
            OVER (PARTITION BY l.bk_code_ligne, th.code_tranche) AS mediane_retard,
        PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY p.retard_declare_min)
            OVER (PARTITION BY l.bk_code_ligne, th.code_tranche) AS p90_retard
    FROM dw.FaitPonctualite AS p
    JOIN dw.DimLigne AS l ON l.sk_ligne = p.sk_ligne
    JOIN dw.DimTrancheHoraire AS th ON th.sk_tranche = p.sk_tranche
)
SELECT
    code_ligne,
    code_tranche,
    libelle_tranche,
    periode,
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
GROUP BY code_ligne, code_tranche, libelle_tranche, periode
ORDER BY code_ligne, code_tranche;
GO

/* Q3 (complément) - Synthèse par tranche horaire, toutes lignes confondues */
;WITH base AS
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
    code_tranche,
    libelle_tranche,
    periode,
    COUNT(*)                                                                                   AS nb_releves,
    CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2))                                        AS retard_moyen_min,
    CAST(MAX(mediane_retard) AS DECIMAL(6,2))                                                  AS retard_median_min,
    CAST(MAX(p90_retard) AS DECIMAL(6,2))                                                      AS retard_p90_min,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 5  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_5min,
    CAST(100.0 * SUM(CASE WHEN retard_declare_min > 10 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(6,2)) AS pct_retard_sup_10min,
    CAST(AVG(1.0 * ecart_horaire_calcule_min) AS DECIMAL(6,2))                                 AS ecart_hr_hp_moyen_min
FROM base
GROUP BY code_tranche, libelle_tranche, periode, ordre_affichage
ORDER BY ordre_affichage;
GO

/* =============================================================================
   Q4 - Liens descriptifs entre fréquentation et ponctualité (drill-across)
   Chaque fait est d'abord agrégé séparément au grain commun (trajet, date),
   porté par les dimensions conformes DimTrajet et DimDate ; seuls ces agrégats
   sont rapprochés. Coefficient de Pearson calculé explicitement :
     r = (n.Sxy - Sx.Sy) / sqrt((n.Sx2 - Sx^2) (n.Sy2 - Sy^2))
   Lecture : association linéaire descriptive, jamais une relation de causalité.
   ============================================================================= */
;WITH freq AS
(
    SELECT f.sk_trajet, f.sk_date,
           SUM(f.nb_passagers)      AS nb_passagers,
           SUM(f.capacite_realisee) AS capacite_realisee
    FROM dw.FaitFrequentation AS f
    WHERE f.nb_trajets_realises = 1
    GROUP BY f.sk_trajet, f.sk_date
),
ponct AS
(
    SELECT p.sk_trajet, p.sk_date,
           SUM(p.nb_releves)                      AS nb_releves,
           AVG(1.0 * p.retard_declare_min)        AS retard_declare_min,
           AVG(1.0 * p.ecart_horaire_calcule_min) AS ecart_hr_hp_min
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_trajet, p.sk_date
),
paires AS
(
    SELECT CAST(100.0 * fr.nb_passagers / NULLIF(fr.capacite_realisee, 0) AS FLOAT) AS x_taux_occupation,
           CAST(fr.nb_passagers AS FLOAT)       AS x_passagers,
           CAST(po.retard_declare_min AS FLOAT) AS y_retard,
           CAST(po.ecart_hr_hp_min AS FLOAT)    AS y_ecart
    FROM ponct AS po
    JOIN freq  AS fr ON fr.sk_trajet = po.sk_trajet AND fr.sk_date = po.sk_date
),
sommes AS
(
    SELECT COUNT(*) AS n,
           SUM(x_taux_occupation) AS sx,  SUM(x_taux_occupation * x_taux_occupation) AS sxx,
           SUM(x_passagers) AS sp,        SUM(x_passagers * x_passagers) AS spp,
           SUM(y_retard) AS sy,           SUM(y_retard * y_retard) AS syy,
           SUM(y_ecart) AS se,            SUM(y_ecart * y_ecart) AS see,
           SUM(x_taux_occupation * y_retard) AS sxy,
           SUM(x_passagers * y_retard)       AS spy,
           SUM(x_taux_occupation * y_ecart)  AS sxe
    FROM paires
)
SELECT
    v.niveau_analyse, v.variable_x, v.variable_y, s.n AS taille_echantillon_n,
    CAST(v.r AS DECIMAL(6,4)) AS coefficient_pearson_r,
    CASE WHEN v.r IS NULL THEN N'Non défini (variance nulle de Y)'
         WHEN ABS(v.r) < 0.1 THEN N'Négligeable'
         WHEN ABS(v.r) < 0.3 THEN N'Faible'
         WHEN ABS(v.r) < 0.5 THEN N'Modérée'
         ELSE N'Forte' END AS intensite_lien
FROM sommes AS s
CROSS APPLY
(
    VALUES
    (N'Course (trajet x date)', N'Taux d''occupation de la course (%)', N'Retard déclaré (min)',
        (s.n * s.sxy - s.sx * s.sy) / NULLIF(SQRT((s.n * s.sxx - POWER(s.sx, 2)) * (s.n * s.syy - POWER(s.sy, 2))), 0)),
    (N'Course (trajet x date)', N'Nombre de passagers de la course', N'Retard déclaré (min)',
        (s.n * s.spy - s.sp * s.sy) / NULLIF(SQRT((s.n * s.spp - POWER(s.sp, 2)) * (s.n * s.syy - POWER(s.sy, 2))), 0)),
    (N'Course (trajet x date)', N'Taux d''occupation de la course (%)', N'Écart HR-HP (min)',
        (s.n * s.sxe - s.sx * s.se) / NULLIF(SQRT((s.n * s.sxx - POWER(s.sx, 2)) * (s.n * s.see - POWER(s.se, 2))), 0))
) AS v (niveau_analyse, variable_x, variable_y, r);
GO

/* Q4 (complément 1) - Retard selon la classe d'occupation de la course observée */
;WITH freq AS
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
    SELECT 100.0 * fr.nb_passagers / NULLIF(fr.capacite_realisee, 0) AS taux_occupation,
           po.nb_releves, po.somme_retard, po.nb_sup5
    FROM ponct AS po
    JOIN freq AS fr ON fr.sk_trajet = po.sk_trajet AND fr.sk_date = po.sk_date
)
SELECT
    c.ordre_classe,
    c.classe_occupation,
    SUM(p.nb_releves)                                                             AS nb_releves,
    CAST(AVG(p.taux_occupation) AS DECIMAL(6,2))                                  AS taux_occupation_moyen_pct,
    CAST(1.0 * SUM(p.somme_retard) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2)) AS retard_moyen_min,
    CAST(100.0 * SUM(p.nb_sup5) / NULLIF(SUM(p.nb_releves), 0) AS DECIMAL(6,2))     AS pct_retard_sup_5min
FROM paires AS p
CROSS APPLY
(
    SELECT CASE WHEN p.taux_occupation < 60  THEN 1
                WHEN p.taux_occupation < 85  THEN 2
                WHEN p.taux_occupation < 100 THEN 3
                ELSE 4 END AS ordre_classe,
           CASE WHEN p.taux_occupation < 60  THEN N'< 60 %'
                WHEN p.taux_occupation < 85  THEN N'60 à 85 %'
                WHEN p.taux_occupation < 100 THEN N'85 à 100 %'
                ELSE N'>= 100 %' END AS classe_occupation
) AS c
GROUP BY c.ordre_classe, c.classe_occupation
ORDER BY c.ordre_classe;
GO

/* Q4 (complément 2) - Niveau ligne (n = 12) : occupation de toutes les courses
   de la ligne vs retard moyen des relevés de la ligne (dimension conforme DimLigne). */
;WITH freq AS
(
    SELECT f.sk_ligne, 100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0) AS taux_occupation
    FROM dw.FaitFrequentation AS f
    GROUP BY f.sk_ligne
),
ponct AS
(
    SELECT p.sk_ligne, COUNT(*) AS nb_releves, AVG(1.0 * p.retard_declare_min) AS retard_moyen
    FROM dw.FaitPonctualite AS p
    GROUP BY p.sk_ligne
),
lignes AS
(
    SELECT l.bk_code_ligne, CAST(fr.taux_occupation AS FLOAT) AS x, CAST(po.retard_moyen AS FLOAT) AS y, po.nb_releves
    FROM dw.DimLigne AS l
    JOIN freq  AS fr ON fr.sk_ligne = l.sk_ligne
    JOIN ponct AS po ON po.sk_ligne = l.sk_ligne
)
SELECT
    N'Ligne' AS niveau_analyse,
    COUNT(*) AS taille_echantillon_n,
    SUM(nb_releves) AS nb_releves_sous_jacents,
    CAST((COUNT(*) * SUM(x * y) - SUM(x) * SUM(y))
         / NULLIF(SQRT((COUNT(*) * SUM(x * x) - POWER(SUM(x), 2)) * (COUNT(*) * SUM(y * y) - POWER(SUM(y), 2))), 0)
         AS DECIMAL(6,4)) AS coefficient_pearson_r
FROM lignes;
GO

/* =============================================================================
   Q5 - Lignes nécessitant un ajustement des horaires
   Score composite /100, normalisation min-max sur les 12 lignes :
     30 % taux de charge pondéré        + 20 % part des courses chargées >= 85 %
   + 30 % part des relevés > 5 min       + 20 % retard moyen déclaré
   Sensibilité : même score en remplaçant le retard déclaré par l'écart HR-HP.
   Classes : >= 60 Prioritaire ; 40 à 60 À surveiller ; < 40 Satisfaisant.
   ============================================================================= */
;WITH freq AS
(
    SELECT f.sk_ligne,
           100.0 * SUM(f.nb_passagers) / NULLIF(SUM(f.capacite_realisee), 0)                         AS taux_charge,
           100.0 * SUM(CAST(f.flag_surcharge_85 AS INT)) / NULLIF(SUM(f.nb_trajets_realises), 0)     AS pct_courses_85
    FROM dw.FaitFrequentation AS f
    GROUP BY f.sk_ligne
),
ponct AS
(
    SELECT p.sk_ligne,
           COUNT(*)                                                                                   AS nb_releves,
           100.0 * SUM(CASE WHEN p.retard_declare_min > 5 THEN 1 ELSE 0 END) / COUNT(*)              AS pct_sup5,
           AVG(1.0 * p.retard_declare_min)                                                           AS retard_moyen,
           100.0 * SUM(CASE WHEN p.ecart_horaire_calcule_min > 5 THEN 1 ELSE 0 END) / COUNT(*)       AS pct_sup5_hrhp,
           AVG(1.0 * p.ecart_horaire_calcule_min)                                                    AS ecart_moyen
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
    RANK() OVER (ORDER BY indice_priorite DESC)          AS rang_priorite,
    code_ligne,
    nom_ligne,
    CAST(taux_charge AS DECIMAL(6,2))                    AS taux_charge_pondere_pct,
    CAST(pct_courses_85 AS DECIMAL(6,2))                 AS pct_courses_charge_85,
    nb_releves,
    CAST(pct_sup5 AS DECIMAL(6,2))                       AS pct_retard_sup_5min,
    CAST(retard_moyen AS DECIMAL(6,2))                   AS retard_moyen_min,
    indice_priorite,
    CASE WHEN indice_priorite >= 60 THEN N'Prioritaire'
         WHEN indice_priorite >= 40 THEN N'À surveiller'
         ELSE N'Satisfaisant' END                        AS classe_priorite,
    indice_priorite_hrhp,
    RANK() OVER (ORDER BY indice_priorite_hrhp DESC)     AS rang_priorite_hrhp
FROM score
ORDER BY rang_priorite, code_ligne;
GO
