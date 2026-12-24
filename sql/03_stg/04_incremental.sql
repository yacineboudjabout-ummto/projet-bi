/* =============================================================================
   Projet BI 04 - Groupe 4 - UMMTO 2026/2027
   Fichier : sql/03_stg/04_incremental.sql
   Base    : BI04_Urbain_STG
   Rôle    : second chargement INCREMENTAL des relevés de ponctualité
             (approfondissement facultatif, énoncé section 5).
     etl.DeltaReleve                  une ligne par relevé reçu : type de delta et résultat
     etl.usp_Inc_Chemin_CSV           chemin du fichier (paramètre, ou dossier enregistré par run_all_sql.bat)
     etl.usp_Inc_Detecter_Delta       numérote les relevés du lot dans l'ODS et les classe
     etl.usp_Inc_Controler_Qualite    delta -> staging, règles DQ, conflits avec l'entrepôt
     etl.usp_Inc_Charger_Fait         MERGE dans dw.FaitPonctualite et résultat par relevé
     etl.usp_Ref_Executer_Increment   même enchaînement sans SSIS (équivalent de Pkg_04_Incremental)
   Les quatre premières sont appelées par les tâches de Pkg_04_Incremental.dtsx.
   Installé par run_incremental.bat : la construction, les packages 00 à 03 et les
   47 contrôles du chargement complet ne dépendent pas de ce script.

   Détection du delta : la clé métier est Ref_Releve, et l'empreinte SHA-256 des
   8 champs bruts est comparée à la dernière version reçue de la même référence.
     INCHANGE  déjà dans l'entrepôt et identique à la dernière version reçue : ignoré
     MODIFIE   déjà dans l'entrepôt, contenu différent : contrôlé puis mis à jour
     NOUVEAU   absent de l'entrepôt : contrôlé puis inséré. Un relevé écarté
               auparavant est donc réexaminé lorsqu'il est renvoyé.
   Seuls NOUVEAU et MODIFIE passent en staging. Les règles DQ et le MERGE sont ceux
   du chargement complet. Une ligne absente du fichier n'est jamais supprimée.
   Une référence déjà chargée qui revient avec un AUTRE trajet n'est pas une
   correction mais un conflit de clé : quarantaine DQ01, l'entrepôt est préservé.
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

IF OBJECT_ID(N'etl.DeltaReleve', N'U') IS NULL
    CREATE TABLE etl.DeltaReleve
    (
        id_lot          INT            NOT NULL,
        num_ligne_csv   SMALLINT       NOT NULL,
        ref_releve      NVARCHAR(100)  NOT NULL,   -- référence normalisée
        empreinte       BINARY(32)     NOT NULL,   -- SHA-256 des 8 champs bruts
        type_delta      VARCHAR(10)    NOT NULL,
        ancien_retard   SMALLINT       NULL,       -- valeur de l'entrepôt avant le lot
        nouveau_retard  SMALLINT       NULL,       -- valeur de l'entrepôt après le lot
        resultat        VARCHAR(12)    NULL,
        CONSTRAINT PK_DeltaReleve PRIMARY KEY CLUSTERED (id_lot, num_ligne_csv),
        CONSTRAINT FK_DeltaReleve_Lot FOREIGN KEY (id_lot) REFERENCES etl.ExecutionLog (id_lot),
        CONSTRAINT CK_DeltaReleve_type CHECK (type_delta IN ('NOUVEAU', 'MODIFIE', 'INCHANGE')),
        CONSTRAINT CK_DeltaReleve_res CHECK (resultat IN ('INSERE', 'MIS_A_JOUR', 'IGNORE', 'SANS_EFFET', 'QUARANTAINE', 'REJETE'))
    );
GO

CREATE OR ALTER PROCEDURE etl.usp_Inc_Chemin_CSV
    @chemin NVARCHAR(400)       -- vide : fichier de démonstration du dossier du projet
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @r NVARCHAR(400) = NULLIF(LTRIM(RTRIM(@chemin)), N'');
    IF @r IS NULL
        SELECT @r = valeur + N'\data\incremental\releves_ponctualite_externes_lot2.csv' FROM etl.Parametre WHERE cle = 'RootDir';
    IF @r IS NULL
        THROW 50053, N'Dossier du projet inconnu : lancer run_all_sql.bat, ou renseigner le paramètre CheminIncrement.', 1;
    SELECT @r AS chemin_csv;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Inc_Detecter_Delta
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @nb INT, @nb_delta INT, @nb_inchanges INT, @fichier NVARCHAR(400), @msg NVARCHAR(400);

    /* Le chargement complet doit avoir été fait : il fournit l'entrepôt et le référentiel du staging */
    IF NOT EXISTS (SELECT 1 FROM BI04_Urbain_DWH.dw.FaitPonctualite)
       OR NOT EXISTS (SELECT 1 FROM stg.Trajet) OR NOT EXISTS (SELECT 1 FROM stg.Frequentation)
        THROW 50051, N'Chargement complet absent : lancer run_etl_ssis.bat avant le chargement incrémental.', 1;

    /* Numéro de ligne physique du fichier : ordre d'insertion + en-tête */
    ;WITH n AS
    (
        SELECT num_ligne_csv, ROW_NUMBER() OVER (ORDER BY id_extraction) + 1 AS num
        FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @id_lot
    )
    UPDATE n SET num_ligne_csv = num;
    SET @nb = @@ROWCOUNT;
    IF @nb = 0
        THROW 50052, N'Le fichier incrémental ne contient aucun relevé.', 1;

    /* Le lot n'est pas inscrit dans ods.LotExtraction, réservé aux images complètes
       (7 tables OLTP + fichier) : le lot courant de l'ODS reste le dernier lot complet. */
    SELECT @fichier = MAX(nom_fichier_source) FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = @id_lot;
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Increment vers ODS', 'ods.PonctualiteExterne', 'EXTRACTION CSV', @nb, @nb, 0, 0, @fichier;

    ;WITH h AS
    (
        SELECT p.id_lot, p.num_ligne_csv, UPPER(LTRIM(RTRIM(p.Ref_Releve))) AS ref_norm,
               HASHBYTES('SHA2_256', CONCAT(p.Ref_Releve, N'|', p.Ref_Trajet, N'|', p.Code_Ligne, N'|', p.Date_Releve, N'|',
                                            p.Arret, N'|', p.Heure_Prevue, N'|', p.Heure_Reelle, N'|', p.Retard_Minutes)) AS empreinte
        FROM BI04_Urbain_ODS.ods.PonctualiteExterne AS p
        WHERE p.id_lot = @id_lot
           OR EXISTS (SELECT 1 FROM etl.ExecutionLog AS e WHERE e.id_lot = p.id_lot AND e.statut = 'SUCCES')
    )
    INSERT INTO etl.DeltaReleve (id_lot, num_ligne_csv, ref_releve, empreinte, type_delta, ancien_retard)
    SELECT @id_lot, n.num_ligne_csv, n.ref_norm, n.empreinte,
           CASE WHEN f.bk_ref_releve IS NULL THEN 'NOUVEAU'
                WHEN EXISTS (SELECT 1 FROM h AS a
                             WHERE a.id_lot = d.dernier_lot AND a.ref_norm = n.ref_norm AND a.empreinte = n.empreinte) THEN 'INCHANGE'
                ELSE 'MODIFIE' END,
           f.retard_declare_min
    FROM h AS n
    OUTER APPLY (SELECT MAX(a.id_lot) AS dernier_lot FROM h AS a WHERE a.id_lot < @id_lot AND a.ref_norm = n.ref_norm) AS d
    LEFT JOIN BI04_Urbain_DWH.dw.FaitPonctualite AS f ON f.bk_ref_releve = n.ref_norm
    WHERE n.id_lot = @id_lot;

    SELECT @nb_delta     = ISNULL(SUM(CASE WHEN type_delta <> 'INCHANGE' THEN 1 ELSE 0 END), 0),
           @nb_inchanges = ISNULL(SUM(CASE WHEN type_delta =  'INCHANGE' THEN 1 ELSE 0 END), 0)
    FROM etl.DeltaReleve WHERE id_lot = @id_lot;

    SET @msg = N'Inchangés ignorés : ' + CAST(@nb_inchanges AS NVARCHAR(10)) + N' ; nouveaux ou modifiés : ' + CAST(@nb_delta AS NVARCHAR(10));
    EXEC etl.usp_Journaliser_Etape @id_lot, 'Detection du delta', 'etl.DeltaReleve', 'DELTA SHA-256', @nb, @nb_delta, 0, 0, @msg;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Inc_Controler_Qualite
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    /* Seul le delta entre en staging */
    TRUNCATE TABLE stg.PonctualiteRaw;
    INSERT INTO stg.PonctualiteRaw (num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue, Heure_Reelle, Retard_Minutes, id_lot)
    SELECT p.num_ligne_csv, p.Ref_Releve, p.Ref_Trajet, p.Code_Ligne, p.Date_Releve, p.Arret, p.Heure_Prevue, p.Heure_Reelle, p.Retard_Minutes, @id_lot
    FROM BI04_Urbain_ODS.ods.PonctualiteExterne AS p
    JOIN etl.DeltaReleve AS d ON d.id_lot = p.id_lot AND d.num_ligne_csv = p.num_ligne_csv
    WHERE p.id_lot = @id_lot AND d.type_delta <> 'INCHANGE';

    /* Règles DQ01 à DQ14 du chargement complet (version T-SQL de référence) */
    EXEC etl.usp_Ref_Controler_Qualite @id_lot;

    /* Conflit avec l'entrepôt : même référence, autre trajet */
    DECLARE @conflit TABLE (num_ligne_csv SMALLINT NOT NULL PRIMARY KEY, commentaire NVARCHAR(300) NOT NULL);
    INSERT INTO @conflit (num_ligne_csv, commentaire)
    SELECT c.num_ligne_csv, N'Référence déjà chargée pour le trajet ' + t.bk_code_trajet + N' (reçue ici pour ' + c.code_trajet + N')'
    FROM stg.PonctualiteClean AS c
    JOIN BI04_Urbain_DWH.dw.FaitPonctualite AS f ON f.bk_ref_releve = c.ref_releve
    JOIN BI04_Urbain_DWH.dw.DimTrajet AS t ON t.sk_trajet = f.sk_trajet
    WHERE t.bk_code_trajet <> c.code_trajet;

    INSERT INTO etl.AnomalieLog (id_lot, num_ligne_csv, ref_releve_brut, champ, valeur_brute, code_regle, decision, valeur_corrigee, commentaire)
    SELECT @id_lot, r.num_ligne_csv, r.Ref_Releve, 'Ref_Releve', r.Ref_Releve, 'DQ01', 'QUARANTAINE', NULL, k.commentaire
    FROM @conflit AS k JOIN stg.PonctualiteRaw AS r ON r.num_ligne_csv = k.num_ligne_csv;

    INSERT INTO stg.RejetQuarantaine (num_ligne_csv, Ref_Releve, Ref_Trajet, Code_Ligne, Date_Releve, Arret, Heure_Prevue,
                                      Heure_Reelle, Retard_Minutes, decision, codes_regles, motif, id_lot)
    SELECT r.num_ligne_csv, r.Ref_Releve, r.Ref_Trajet, r.Code_Ligne, r.Date_Releve, r.Arret, r.Heure_Prevue,
           r.Heure_Reelle, r.Retard_Minutes, 'QUARANTAINE', 'DQ01', N'DQ01 ' + k.commentaire, @id_lot
    FROM @conflit AS k JOIN stg.PonctualiteRaw AS r ON r.num_ligne_csv = k.num_ligne_csv;

    DELETE c FROM stg.PonctualiteClean AS c JOIN @conflit AS k ON k.num_ligne_csv = c.num_ligne_csv;

    EXEC etl.usp_Bilan_Qualite @id_lot;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Inc_Charger_Fait
    @id_lot INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    EXEC etl.usp_Charger_FaitPonctualite @id_lot;

    UPDATE d
       SET nouveau_retard = f.retard_declare_min,
           resultat = CASE WHEN d.type_delta = 'INCHANGE'   THEN 'IGNORE'
                           WHEN q.decision IS NOT NULL      THEN q.decision
                           WHEN f.id_lot_etl <> @id_lot     THEN 'SANS_EFFET'
                           WHEN d.type_delta = 'NOUVEAU'    THEN 'INSERE'
                           ELSE 'MIS_A_JOUR' END
    FROM etl.DeltaReleve AS d
    LEFT JOIN stg.RejetQuarantaine AS q ON q.num_ligne_csv = d.num_ligne_csv
    LEFT JOIN BI04_Urbain_DWH.dw.FaitPonctualite AS f ON f.bk_ref_releve = d.ref_releve
    WHERE d.id_lot = @id_lot;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_Ref_Executer_Increment
    @chemin_csv NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_lot INT;
    DECLARE @l TABLE (id_lot INT);
    INSERT INTO @l EXEC etl.usp_Initialiser_Lot 0, N'Version T-SQL de référence : chargement INCREMENTAL des relevés', 'T-SQL';
    SELECT @id_lot = id_lot FROM @l;

    BEGIN TRY
        BEGIN TRANSACTION;
        DELETE FROM BI04_Urbain_ODS.ods.PonctualiteExterne WHERE id_lot = 0;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT BI04_Urbain_ODS.ods.vw_Import_CSV FROM ''' + REPLACE(@chemin_csv, N'''', N'''''')
            + N''' WITH (CODEPAGE = ''65001'', FIRSTROW = 2, FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0d0a'');';
        EXEC sys.sp_executesql @sql;

        UPDATE BI04_Urbain_ODS.ods.PonctualiteExterne
           SET id_lot = @id_lot, nom_fichier_source = N'releves_ponctualite_externes_lot2.csv',
               Ref_Releve = ISNULL(Ref_Releve, N''), Ref_Trajet = ISNULL(Ref_Trajet, N''), Code_Ligne = ISNULL(Code_Ligne, N''),
               Date_Releve = ISNULL(Date_Releve, N''), Arret = ISNULL(Arret, N''), Heure_Prevue = ISNULL(Heure_Prevue, N''),
               Heure_Reelle = ISNULL(Heure_Reelle, N''), Retard_Minutes = ISNULL(Retard_Minutes, N'')
         WHERE id_lot = 0;

        EXEC etl.usp_Inc_Detecter_Delta @id_lot;
        EXEC etl.usp_Inc_Controler_Qualite @id_lot;
        EXEC etl.usp_Inc_Charger_Fait @id_lot;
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
