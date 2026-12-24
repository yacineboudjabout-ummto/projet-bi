/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/04_dw/02_populate_static_dims.sql
   Base    : BI04_Urbain_DWH
   Rôle    : dimensions statiques et membres inconnus.
     - dw.DimDate : 181 jours (01/01/2026 -> 30/06/2026) + membre -1
     - dw.DimTrancheHoraire : 6 tranches couvrant 00:00-23:59 + membre -1
     - membres inconnus (-1) de DimLigne, DimTrajet, DimVehicule, DimArret
   Le script est rejouable : chaque insertion est conditionnée (NOT EXISTS).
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

/* ------------------------------------------------------------------ DimDate */
IF NOT EXISTS (SELECT 1 FROM dw.DimDate WHERE sk_date = -1)
    INSERT INTO dw.DimDate (sk_date, date_complete, jour_du_mois, jour_semaine_iso, nom_jour, semaine_iso,
                            num_mois, nom_mois, annee_mois, trimestre, semestre, annee,
                            est_weekend, est_ferie, libelle_ferie, type_jour)
    VALUES (-1, '19000101', 0, 0, N'Inconnu', 0, 0, N'Inconnu', '0000-00', 0, 0, 0, 0, 0, NULL, N'Inconnu');

;WITH jours AS
(
    SELECT TOP (181) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, CAST('20260101' AS DATE)) AS d
    FROM (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS a(x)
    CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS b(x)
),
attributs AS
(
    SELECT
        d,
        DATEDIFF(DAY, '20251229', d) % 7 + 1 AS jour_iso,   -- indépendant de DATEFIRST
        CASE
            WHEN MONTH(d) = 1 AND DAY(d) = 1  THEN N'Nouvel An'
            WHEN MONTH(d) = 1 AND DAY(d) = 12 THEN N'Yennayer (Nouvel An amazigh)'
            WHEN MONTH(d) = 5 AND DAY(d) = 1  THEN N'Fête du Travail'
        END AS libelle_ferie
    FROM jours
)
INSERT INTO dw.DimDate (sk_date, date_complete, jour_du_mois, jour_semaine_iso, nom_jour, semaine_iso,
                        num_mois, nom_mois, annee_mois, trimestre, semestre, annee,
                        est_weekend, est_ferie, libelle_ferie, type_jour)
SELECT
    YEAR(a.d) * 10000 + MONTH(a.d) * 100 + DAY(a.d),
    a.d,
    DAY(a.d),
    a.jour_iso,
    CHOOSE(a.jour_iso, N'Lundi', N'Mardi', N'Mercredi', N'Jeudi', N'Vendredi', N'Samedi', N'Dimanche'),
    DATEPART(ISO_WEEK, a.d),
    MONTH(a.d),
    CHOOSE(MONTH(a.d), N'Janvier', N'Février', N'Mars', N'Avril', N'Mai', N'Juin',
                       N'Juillet', N'Août', N'Septembre', N'Octobre', N'Novembre', N'Décembre'),
    CONVERT(CHAR(7), a.d, 126),
    DATEPART(QUARTER, a.d),
    CASE WHEN MONTH(a.d) <= 6 THEN 1 ELSE 2 END,
    YEAR(a.d),
    CASE WHEN a.jour_iso IN (5, 6) THEN 1 ELSE 0 END,
    CASE WHEN a.libelle_ferie IS NULL THEN 0 ELSE 1 END,
    a.libelle_ferie,
    CASE WHEN a.libelle_ferie IS NOT NULL THEN N'Férié'
         WHEN a.jour_iso IN (5, 6) THEN N'Week-end'
         ELSE N'Ouvrable' END
FROM attributs AS a
WHERE NOT EXISTS (SELECT 1 FROM dw.DimDate AS x WHERE x.date_complete = a.d);
GO

/* -------------------------------------------------------- DimTrancheHoraire */
SET IDENTITY_INSERT dw.DimTrancheHoraire ON;
MERGE dw.DimTrancheHoraire AS t
USING (VALUES
    (-1, 'TH00', N'Tranche inconnue',          '00:00:00', '00:00:00', N'Inconnue', N'Inconnue',   0),
    ( 1, 'TH01', N'Nuit (00:00-05:59)',        '00:00:00', '05:59:59', N'Creuse',   N'Nuit',       1),
    ( 2, 'TH02', N'Pointe matin (06:00-08:59)', '06:00:00', '08:59:59', N'Pointe',  N'Matin',      2),
    ( 3, 'TH03', N'Matinée (09:00-11:59)',     '09:00:00', '11:59:59', N'Creuse',   N'Matin',      3),
    ( 4, 'TH04', N'Mi-journée (12:00-15:59)',  '12:00:00', '15:59:59', N'Creuse',   N'Après-midi', 4),
    ( 5, 'TH05', N'Pointe soir (16:00-18:59)', '16:00:00', '18:59:59', N'Pointe',   N'Après-midi', 5),
    ( 6, 'TH06', N'Soirée (19:00-23:59)',      '19:00:00', '23:59:59', N'Creuse',   N'Soir',       6)
) AS s (sk_tranche, code_tranche, libelle_tranche, heure_debut, heure_fin, periode, demi_journee, ordre_affichage)
ON t.sk_tranche = s.sk_tranche
WHEN NOT MATCHED BY TARGET THEN
    INSERT (sk_tranche, code_tranche, libelle_tranche, heure_debut, heure_fin, periode, demi_journee, ordre_affichage)
    VALUES (s.sk_tranche, s.code_tranche, s.libelle_tranche, CAST(s.heure_debut AS TIME(0)), CAST(s.heure_fin AS TIME(0)),
            s.periode, s.demi_journee, s.ordre_affichage);
SET IDENTITY_INSERT dw.DimTrancheHoraire OFF;
GO

/* ------------------------------------------- Membres inconnus (-1) des autres dimensions */
IF NOT EXISTS (SELECT 1 FROM dw.DimLigne WHERE sk_ligne = -1)
BEGIN
    SET IDENTITY_INSERT dw.DimLigne ON;
    INSERT INTO dw.DimLigne (sk_ligne, bk_code_ligne, nom_ligne, categorie_ligne, reseau)
    VALUES (-1, 'LIG-???', N'Ligne inconnue', N'Inconnue', N'Inconnu');
    SET IDENTITY_INSERT dw.DimLigne OFF;
END;

IF NOT EXISTS (SELECT 1 FROM dw.DimTrajet WHERE sk_trajet = -1)
BEGIN
    SET IDENTITY_INSERT dw.DimTrajet ON;
    INSERT INTO dw.DimTrajet (sk_trajet, bk_code_trajet, code_ligne, nom_ligne, categorie_ligne, reseau)
    VALUES (-1, 'TRJ-???', 'LIG-???', N'Ligne inconnue', N'Inconnue', N'Inconnu');
    SET IDENTITY_INSERT dw.DimTrajet OFF;
END;

IF NOT EXISTS (SELECT 1 FROM dw.DimVehicule WHERE sk_vehicule = -1)
BEGIN
    SET IDENTITY_INSERT dw.DimVehicule ON;
    INSERT INTO dw.DimVehicule (sk_vehicule, bk_code_vehicule, code_type, libelle_type, capacite_totale,
                                places_assises, energie, annee_mise_service, classe_age, statut_parc)
    VALUES (-1, 'VEH-???', '?', N'Sans véhicule (course annulée)', 0, 0, N'Inconnue', NULL, N'Inconnue', N'Inconnu');
    SET IDENTITY_INSERT dw.DimVehicule OFF;
END;

IF NOT EXISTS (SELECT 1 FROM dw.DimArret WHERE sk_arret = -1)
BEGIN
    SET IDENTITY_INSERT dw.DimArret ON;
    INSERT INTO dw.DimArret (sk_arret, bk_code_arret, nom_arret, zone_tarifaire, type_arret, reseau, est_point_controle)
    VALUES (-1, 'ARR-???', N'Arrêt inconnu', N'Inconnue', N'Inconnu', N'Inconnu', 0);
    SET IDENTITY_INSERT dw.DimArret OFF;
END;
GO

SELECT 'dw.DimDate' AS dimension, COUNT(*) AS nb_membres, SUM(CASE WHEN sk_date = -1 THEN 1 ELSE 0 END) AS membre_inconnu FROM dw.DimDate
UNION ALL SELECT 'dw.DimTrancheHoraire', COUNT(*), SUM(CASE WHEN sk_tranche = -1 THEN 1 ELSE 0 END) FROM dw.DimTrancheHoraire
UNION ALL SELECT 'dw.DimLigne', COUNT(*), SUM(CASE WHEN sk_ligne = -1 THEN 1 ELSE 0 END) FROM dw.DimLigne
UNION ALL SELECT 'dw.DimTrajet', COUNT(*), SUM(CASE WHEN sk_trajet = -1 THEN 1 ELSE 0 END) FROM dw.DimTrajet
UNION ALL SELECT 'dw.DimVehicule', COUNT(*), SUM(CASE WHEN sk_vehicule = -1 THEN 1 ELSE 0 END) FROM dw.DimVehicule
UNION ALL SELECT 'dw.DimArret', COUNT(*), SUM(CASE WHEN sk_arret = -1 THEN 1 ELSE 0 END) FROM dw.DimArret;
GO
