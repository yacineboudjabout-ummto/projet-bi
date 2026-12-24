/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/01_oltp/02_seed_oltp.sql
   Base    : BI04_Urbain_OLTP
   Rôle    : alimentation reproductible (seed fixe, sans aléa) du système OLTP.
             12 lignes, 8 arrêts, 3 types de véhicule, 66 véhicules,
             60 trajets récurrents, 180 horaires planifiés,
             60 trajets x 181 jours = 10 860 exécutions (S1 2026).

   Hypothèses de simulation (reprises dans le rapport, partie 2) :
     H1  Chaque ligne exploite 5 services planifiés récurrents (rang 1 à 5) ;
         le trajet TRJ-n appartient à LIG-((n - 1) mod 12 + 1).
     H2  Chaque trajet passe par 3 arrêts : terminus de départ (HP - 15 min),
         point de contrôle de la ligne (HP), terminus d'arrivée (HP + 20 min).
         Le couple (point de contrôle, HP) de chaque ligne est celui observé
         dans le fichier externe (LIG-001 Centre 07:15 ... LIG-012 Hôpital 18:15).
     H3  Capacités : articulé 150 places, standard 100, midibus 60
         (places debout incluses).
     H4  Demande de référence par course (jour ouvrable) propre à chaque ligne,
         modulée par : jour (week-end algérien vendredi 45 %, samedi 70 %),
         jours fériés civils (1er janvier, Yennayer 12 janvier, 1er mai : 40 %),
         mois (janvier 100 %, février 101 %, mars 96 %, avril 100 %, mai 103 %,
         juin 90 % ; 70 % en juin pour les lignes universitaires LIG-002,
         LIG-006, LIG-010), rang du service (112 % à 92 %) et un bruit
         pseudo-aléatoire déterministe de 85 % à 115 %.
     H5  La charge est plafonnée à 120 % de la capacité du véhicule réel.
     H6  Substitution par un véhicule de réserve (standard) lorsque
         (n * 69069 + j * 7919) mod 29 = 0, n = numéro du trajet, j = rang du jour.
     H7  Annulation lorsque (n * 48271 + j * 16807 + 13) mod 397 = 0
         (27 courses). Contrôle : aucune annulation ne touche un couple
         (trajet, date) observé dans le fichier externe.
     H8  RG12 : aucune heure réelle ni aucun retard n'est simulé ici.
   Toute l'arithmétique est entière (BIGINT) : résultat identique à chaque
   exécution et sur toute version de SQL Server.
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

BEGIN TRANSACTION;

/* Vidage dans l'ordre inverse des dépendances (réexécution du seed) */
DELETE FROM oltp.Frequentation;
DELETE FROM oltp.HorairePlanifie;
DELETE FROM oltp.Trajet;
DELETE FROM oltp.Vehicule;
DELETE FROM oltp.TypeVehicule;
DELETE FROM oltp.Arret;
DELETE FROM oltp.Ligne;
DBCC CHECKIDENT ('oltp.HorairePlanifie', RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('oltp.Frequentation', RESEED, 0) WITH NO_INFOMSGS;

/* ------------------------------------------------------------------ ARRETS */
INSERT INTO oltp.Arret (code_arret, nom_arret, zone_tarifaire, type_arret)
VALUES
    ('ARR-001', N'Centre',         N'Zone A', N'Pôle d''échanges'),
    ('ARR-002', N'Université',     N'Zone B', N'Arrêt principal'),
    ('ARR-003', N'Gare',           N'Zone A', N'Pôle d''échanges'),
    ('ARR-004', N'Hôpital',        N'Zone B', N'Arrêt principal'),
    ('ARR-005', N'Terminus Nord',  N'Zone C', N'Terminus'),
    ('ARR-006', N'Terminus Sud',   N'Zone C', N'Terminus'),
    ('ARR-007', N'Terminus Est',   N'Zone C', N'Terminus'),
    ('ARR-008', N'Terminus Ouest', N'Zone C', N'Terminus');

/* Garde-fou d'encodage : si le fichier a été lu dans une mauvaise page de codes,
   les libellés accentués sont altérés et le rapprochement avec le CSV échouerait. */
IF NOT EXISTS (SELECT 1 FROM oltp.Arret WHERE nom_arret = N'Universit' + NCHAR(233))
   OR NOT EXISTS (SELECT 1 FROM oltp.Arret WHERE nom_arret = N'H' + NCHAR(244) + N'pital')
    THROW 50001, N'Encodage incorrect : ouvrir et exécuter ce script en UTF-8 (voir README, dépannage).', 1;

/* ---------------------------------------------------------- TYPES DE VEHICULE */
INSERT INTO oltp.TypeVehicule (code_type, libelle_type, capacite_totale, places_assises)
VALUES
    ('ART', N'Bus articulé 18 m', 150, 45),
    ('STD', N'Bus standard 12 m', 100, 32),
    ('MID', N'Midibus 9 m',        60, 22);

/* ------------------------------------------------------------------- LIGNES */
/* Paramètres de simulation par ligne (table de travail, non persistée) */
DECLARE @param TABLE
(
    num_ligne        INT          NOT NULL PRIMARY KEY,
    categorie        NVARCHAR(30) NOT NULL,
    longueur_km      DECIMAL(5,2) NOT NULL,
    code_type        VARCHAR(5)   NOT NULL,
    demande_ref      BIGINT       NOT NULL,   -- passagers par course, jour ouvrable de référence
    est_universitaire BIT         NOT NULL
);
INSERT INTO @param (num_ligne, categorie, longueur_km, code_type, demande_ref, est_universitaire)
VALUES
    ( 1, N'Structurante', 14.20, 'ART', 135, 0),
    ( 2, N'Structurante', 16.80, 'ART', 145, 1),
    ( 3, N'Principale',   11.50, 'STD',  78, 0),
    ( 4, N'Principale',   12.30, 'STD',  88, 0),
    ( 5, N'Principale',    9.70, 'STD',  70, 0),
    ( 6, N'Principale',   10.90, 'STD',  92, 1),
    ( 7, N'Desserte',      7.40, 'MID',  52, 0),
    ( 8, N'Principale',   12.10, 'STD',  74, 0),
    ( 9, N'Principale',   10.20, 'STD',  71, 0),
    (10, N'Structurante', 15.60, 'ART', 130, 1),
    (11, N'Structurante', 17.30, 'ART', 142, 0),
    (12, N'Principale',   13.40, 'STD',  86, 0);

/* Arrêts : point de contrôle = ARR-(1 + (L-1) mod 4) ; terminus départ = ARR-(5 + (L-1) mod 4) ;
   terminus arrivée = ARR-(5 + L mod 4) ; heure de contrôle = 06:15 + L heures. */
INSERT INTO oltp.Ligne (code_ligne, nom_ligne, categorie_ligne, longueur_km, date_mise_service, est_active)
SELECT
    'LIG-' + RIGHT('000' + CAST(p.num_ligne AS VARCHAR(3)), 3),
    N'Ligne ' + RIGHT('00' + CAST(p.num_ligne AS VARCHAR(2)), 2) + N' : '
        + ad.nom_arret + N' - ' + ac.nom_arret + N' - ' + aa.nom_arret,
    p.categorie,
    p.longueur_km,
    DATEFROMPARTS(2008 + p.num_ligne % 9, 1 + p.num_ligne % 12, 1),
    1
FROM @param AS p
JOIN oltp.Arret AS ac ON ac.code_arret = 'ARR-00' + CAST(1 + (p.num_ligne - 1) % 4 AS VARCHAR(1))
JOIN oltp.Arret AS ad ON ad.code_arret = 'ARR-00' + CAST(5 + (p.num_ligne - 1) % 4 AS VARCHAR(1))
JOIN oltp.Arret AS aa ON aa.code_arret = 'ARR-00' + CAST(5 + p.num_ligne % 4 AS VARCHAR(1));

/* --------------------------------------------------------------- VEHICULES */
/* 60 véhicules titulaires (VEH-n titulaire de TRJ-n) + 6 véhicules de réserve standard */
;WITH n60 AS
(
    SELECT TOP (66) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
    FROM (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS a(x)
    CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0)) AS b(x)
)
INSERT INTO oltp.Vehicule (code_vehicule, code_type, energie, annee_mise_service, statut_parc)
SELECT
    'VEH-' + RIGHT('000' + CAST(n.n AS VARCHAR(3)), 3),
    CASE WHEN n.n <= 60 THEN p.code_type ELSE 'STD' END,
    CASE WHEN n.n % 5 = 0 THEN N'Électrique' WHEN n.n % 3 = 0 THEN N'GNC' ELSE N'Diesel' END,
    CASE WHEN n.n <= 60 THEN 2010 + (n.n * 7) % 15 ELSE 2008 + n.n % 4 END,
    CASE WHEN n.n <= 60 THEN N'Titulaire' ELSE N'Réserve' END
FROM n60 AS n
LEFT JOIN @param AS p ON p.num_ligne = (n.n - 1) % 12 + 1 AND n.n <= 60;

/* ----------------------------------------------------------------- TRAJETS */
;WITH n60 AS
(
    SELECT TOP (60) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
    FROM (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS a(x)
    CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0)) AS b(x)
)
INSERT INTO oltp.Trajet (code_trajet, code_ligne, rang_service, heure_depart, code_vehicule_titulaire, est_actif)
SELECT
    'TRJ-' + RIGHT('000' + CAST(n AS VARCHAR(3)), 3),
    'LIG-' + RIGHT('000' + CAST((n - 1) % 12 + 1 AS VARCHAR(3)), 3),
    (n - 1) / 12 + 1,
    DATEADD(MINUTE, -15, TIMEFROMPARTS(6 + (n - 1) % 12 + 1, 15, 0, 0, 0)),
    'VEH-' + RIGHT('000' + CAST(n AS VARCHAR(3)), 3),
    1
FROM n60;

/* -------------------------------------------------------- HORAIRES PLANIFIES */
INSERT INTO oltp.HorairePlanifie (code_trajet, code_arret, ordre_passage, heure_prevue, est_point_controle)
SELECT t.code_trajet, x.code_arret, x.ordre, x.heure, x.controle
FROM oltp.Trajet AS t
CROSS APPLY (SELECT CAST(SUBSTRING(t.code_ligne, 5, 3) AS INT) AS L) AS l
CROSS APPLY (SELECT TIMEFROMPARTS(6 + l.L, 15, 0, 0, 0) AS hp) AS h
CROSS APPLY
(
    VALUES
        (1, 'ARR-00' + CAST(5 + (l.L - 1) % 4 AS VARCHAR(1)), DATEADD(MINUTE, -15, h.hp), CAST(0 AS BIT)),
        (2, 'ARR-00' + CAST(1 + (l.L - 1) % 4 AS VARCHAR(1)), h.hp,                       CAST(1 AS BIT)),
        (3, 'ARR-00' + CAST(5 + l.L % 4 AS VARCHAR(1)),       DATEADD(MINUTE,  20, h.hp), CAST(0 AS BIT))
) AS x(ordre, code_arret, heure, controle);

/* ------------------------------------------------------------ FREQUENTATION */
;WITH jours AS
(
    SELECT TOP (181) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS BIGINT) AS j
    FROM (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS a(x)
    CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) AS b(x)
),
base AS
(
    SELECT
        t.code_trajet,
        CAST(SUBSTRING(t.code_trajet, 5, 3) AS BIGINT)            AS n,
        jr.j,
        DATEADD(DAY, CAST(jr.j AS INT) - 1, CAST('20260101' AS DATE)) AS d,
        t.rang_service,
        t.code_vehicule_titulaire,
        p.demande_ref,
        p.est_universitaire
    FROM oltp.Trajet AS t
    JOIN @param AS p ON p.num_ligne = CAST(SUBSTRING(t.code_ligne, 5, 3) AS INT)
    CROSS JOIN jours AS jr
),
calc AS
(
    SELECT
        b.*,
        /* jour ISO indépendant de DATEFIRST : 2025-12-29 est un lundi */
        DATEDIFF(DAY, '20251229', b.d) % 7 + 1 AS jour_iso,
        CASE WHEN (b.n * 48271 + b.j * 16807 + 13) % 397 = 0 THEN 1 ELSE 0 END AS est_annule,
        CASE WHEN (b.n * 69069 + b.j * 7919) % 29 = 0
             THEN 'VEH-' + RIGHT('000' + CAST(61 + b.n % 6 AS VARCHAR(3)), 3)
             ELSE b.code_vehicule_titulaire END AS vehicule_reel,
        850 + (b.n * CAST(2654435761 AS BIGINT) + b.j * 40503 + b.n * b.j * 97) % 301 AS f_bruit,
        CAST(1120 - 40 * b.rang_service AS BIGINT) AS f_rang
    FROM base AS b
),
facteurs AS
(
    SELECT
        c.*,
        CAST(CASE
            WHEN (MONTH(c.d) = 1 AND DAY(c.d) IN (1, 12)) OR (MONTH(c.d) = 5 AND DAY(c.d) = 1) THEN 400
            WHEN c.jour_iso = 5 THEN 450
            WHEN c.jour_iso = 6 THEN 700
            ELSE 1000 END AS BIGINT) AS f_jour,
        CAST(CASE MONTH(c.d)
            WHEN 1 THEN 1000 WHEN 2 THEN 1010 WHEN 3 THEN 960
            WHEN 4 THEN 1000 WHEN 5 THEN 1030
            ELSE CASE WHEN c.est_universitaire = 1 THEN 700 ELSE 900 END END AS BIGINT) AS f_mois
    FROM calc AS c
)
INSERT INTO oltp.Frequentation (code_trajet, date_execution, statut_execution, code_vehicule_reel, nb_passagers, motif_annulation)
SELECT
    f.code_trajet,
    f.d,
    CASE WHEN f.est_annule = 1 THEN 'ANNULE' ELSE 'REALISE' END,
    CASE WHEN f.est_annule = 1 THEN NULL ELSE f.vehicule_reel END,
    CASE WHEN f.est_annule = 1 THEN NULL
         ELSE CAST(CASE
                  WHEN f.demande_ref * f.f_jour * f.f_mois * f.f_rang * f.f_bruit / 1000000000000 > tv.capacite_totale * 120 / 100
                  THEN tv.capacite_totale * 120 / 100
                  ELSE f.demande_ref * f.f_jour * f.f_mois * f.f_rang * f.f_bruit / 1000000000000
              END AS SMALLINT) END,
    CASE WHEN f.est_annule = 0 THEN NULL
         ELSE CHOOSE((f.n + f.j) % 3 + 1, N'Panne véhicule', N'Absence conducteur', N'Perturbation de voirie') END
FROM facteurs AS f
JOIN oltp.Vehicule AS v ON v.code_vehicule = f.vehicule_reel
JOIN oltp.TypeVehicule AS tv ON tv.code_type = v.code_type;

COMMIT TRANSACTION;
GO

/* Contrôle de volumétrie du seed */
SELECT 'oltp.Ligne' AS table_oltp, COUNT(*) AS nb_lignes FROM oltp.Ligne
UNION ALL SELECT 'oltp.Arret', COUNT(*) FROM oltp.Arret
UNION ALL SELECT 'oltp.TypeVehicule', COUNT(*) FROM oltp.TypeVehicule
UNION ALL SELECT 'oltp.Vehicule', COUNT(*) FROM oltp.Vehicule
UNION ALL SELECT 'oltp.Trajet', COUNT(*) FROM oltp.Trajet
UNION ALL SELECT 'oltp.HorairePlanifie', COUNT(*) FROM oltp.HorairePlanifie
UNION ALL SELECT 'oltp.Frequentation', COUNT(*) FROM oltp.Frequentation;

SELECT statut_execution, COUNT(*) AS nb_executions,
       SUM(CASE WHEN f.code_vehicule_reel <> t.code_vehicule_titulaire THEN 1 ELSE 0 END) AS nb_substitutions,
       SUM(CAST(f.nb_passagers AS INT)) AS total_passagers
FROM oltp.Frequentation AS f
JOIN oltp.Trajet AS t ON t.code_trajet = f.code_trajet
GROUP BY statut_execution;
GO
