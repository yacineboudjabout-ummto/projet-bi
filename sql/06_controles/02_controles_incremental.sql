/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/06_controles/02_controles_incremental.sql
   Rôle    : contrôles du chargement incrémental de démonstration
             (data/incremental/releves_ponctualite_externes_lot2.csv, 15 relevés),
             après deux exécutions successives. Erreur 50098 si un contrôle est KO.
   ============================================================================= */
USE [BI04_Urbain_STG];
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @lot2 INT = (SELECT MAX(d.id_lot) FROM etl.DeltaReleve AS d JOIN etl.ExecutionLog AS e ON e.id_lot = d.id_lot AND e.statut = 'SUCCES');
DECLARE @lot1 INT = (SELECT MAX(d.id_lot) FROM etl.DeltaReleve AS d JOIN etl.ExecutionLog AS e ON e.id_lot = d.id_lot AND e.statut = 'SUCCES'
                     WHERE d.id_lot < @lot2);
DECLARE @lot0 INT = (SELECT MAX(id_lot) FROM etl.EtatLot WHERE id_lot < @lot1);   -- lot précédant la démonstration

PRINT N'=== Premier lot incrémental : résultat par relevé, puis journal';
SELECT num_ligne_csv, ref_releve, type_delta, resultat, ancien_retard, nouveau_retard
FROM etl.DeltaReleve WHERE id_lot = @lot1 ORDER BY num_ligne_csv;
SELECT etape, objet_cible, operation, nb_lues, nb_inserees, nb_mises_a_jour, nb_rejetees, message
FROM etl.StepLog WHERE id_lot = @lot1 ORDER BY id_etape;
PRINT N'=== Indicateurs après chargement (référence : 92 relevés, 9.92 min, 29.35 %)';
SELECT COUNT(*) AS nb_releves, CAST(AVG(1.0 * retard_declare_min) AS DECIMAL(6,2)) AS retard_moyen_min,
       CAST(100.0 * AVG(1.0 * flag_ponctuel_5min) AS DECIMAL(6,2)) AS ponctualite_5min_pct
FROM BI04_Urbain_DWH.dw.FaitPonctualite;

DECLARE @c TABLE (ordre INT IDENTITY(1,1), controle NVARCHAR(150) NOT NULL, attendu NVARCHAR(60) NOT NULL, obtenu NVARCHAR(60) NULL);

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Relevés reçus au premier lot incrémental', N'15', CAST(COUNT(*) AS NVARCHAR(60)) FROM etl.DeltaReleve WHERE id_lot = @lot1;

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Premier lot : reçus = inchangés + valides + corrigés + quarantaine + rejetés', N'15',
       CAST((SELECT COUNT(*) FROM etl.DeltaReleve WHERE id_lot = @lot1 AND type_delta = 'INCHANGE')
            + e.nb_valides + e.nb_corrigees + e.nb_quarantaine + e.nb_rejetees AS NVARCHAR(60))
FROM etl.ExecutionLog AS e WHERE e.id_lot = @lot1;

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Relevés dans dw.FaitPonctualite : 92 + 10 nouveaux', N'102', CAST(COUNT(*) AS NVARCHAR(60)) FROM BI04_Urbain_DWH.dw.FaitPonctualite;

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Double comptage : références en double dans le fait', N'0', CAST(COUNT(*) - COUNT(DISTINCT bk_ref_releve) AS NVARCHAR(60))
FROM BI04_Urbain_DWH.dw.FaitPonctualite;

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'PON-003 corrigé par le prestataire : retard passé de 3 à 10 min', N'10',
       CAST((SELECT retard_declare_min FROM BI04_Urbain_DWH.dw.FaitPonctualite WHERE bk_ref_releve = 'PON-003') AS NVARCHAR(60));

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'PON-004 en conflit de clé : trajet d''origine conservé', N'TRJ-005',
       (SELECT CAST(t.bk_code_trajet AS NVARCHAR(60)) FROM BI04_Urbain_DWH.dw.FaitPonctualite AS f
        JOIN BI04_Urbain_DWH.dw.DimTrajet AS t ON t.sk_trajet = f.sk_trajet WHERE f.bk_ref_releve = 'PON-004');

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'PON-107 hors période (02/07/2026) : absent du fait', N'0', CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_DWH.dw.FaitPonctualite WHERE bk_ref_releve = 'PON-107';

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Fait ponctualité : clés de dimension inconnues (-1)', N'0', CAST(COUNT(*) AS NVARCHAR(60))
FROM BI04_Urbain_DWH.dw.FaitPonctualite WHERE -1 IN (sk_date, sk_ligne, sk_trajet, sk_arret, sk_tranche);

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Objets non concernés restés identiques (fait fréquentation et 4 dimensions)', N'5', CAST(COUNT(*) AS NVARCHAR(60))
FROM etl.EtatLot AS a JOIN etl.EtatLot AS b ON b.objet = a.objet AND b.id_lot = @lot1
WHERE a.id_lot = @lot0 AND a.objet LIKE 'dw.%' AND a.objet <> 'dw.FaitPonctualite'
  AND a.nb_lignes = b.nb_lignes AND ISNULL(a.somme_ctrl, 0) = ISNULL(b.somme_ctrl, 0);

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Rejeu du même fichier : insertions et mises à jour dans le fait', N'0', CAST(ISNULL(SUM(nb_inserees + nb_mises_a_jour), -1) AS NVARCHAR(60))
FROM etl.StepLog WHERE id_lot = @lot2 AND etape = 'Faits';

INSERT INTO @c (controle, attendu, obtenu)
SELECT N'Rejeu du même fichier : entrepôt identique (6 objets)', N'6', CAST(COUNT(*) AS NVARCHAR(60))
FROM etl.EtatLot AS a JOIN etl.EtatLot AS b ON b.objet = a.objet AND b.id_lot = @lot2
WHERE a.id_lot = @lot1 AND a.objet LIKE 'dw.%' AND a.nb_lignes = b.nb_lignes AND ISNULL(a.somme_ctrl, 0) = ISNULL(b.somme_ctrl, 0);

PRINT N'=== Contrôles du chargement incrémental';
SELECT ordre, controle, attendu, obtenu, CASE WHEN attendu = obtenu THEN 'OK' ELSE 'KO' END AS resultat FROM @c ORDER BY ordre;

DECLARE @ko INT = (SELECT COUNT(*) FROM @c WHERE obtenu IS NULL OR attendu <> obtenu);
SELECT COUNT(*) AS nb_controles, COUNT(*) - @ko AS nb_ok, @ko AS nb_ko FROM @c;
IF @ko > 0
    THROW 50098, N'Au moins un contrôle du chargement incrémental est KO : voir la colonne resultat.', 1;
GO
