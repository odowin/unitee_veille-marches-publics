-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  05_transactions.sql
--  Scénarios transactionnels : COMMIT / ROLLBACK / gestion erreurs
-- ============================================================

USE veille_unitee;

-- ============================================================
-- SCÉNARIO 1 : Insertion unitaire avec mots-clés
-- Atomique : si l'association de mots-clés échoue,
--            l'annonce n'est pas persistée dans un état incomplet
-- ============================================================

START TRANSACTION;

  -- Étape 1 : insertion de l'annonce
  INSERT INTO annonce (id_externe, id_source, titre, budget, date_pub, date_limite, lien)
  VALUES (
    'BOAMP-2025-TX01',
    1,
    'Classes modulaires école primaire Bordeaux',
    320000,
    '2025-06-01',
    '2025-09-15',
    'https://boamp.fr/BOAMP-2025-TX01'
  );

  SET @id_new = LAST_INSERT_ID();

  -- Étape 2 : association des mots-clés
  -- Si l'un des id_mot_cle n'existe pas → FOREIGN KEY violation → ROLLBACK
  INSERT INTO annonce_mot_cle (id_annonce, id_mot_cle) VALUES
    (@id_new, 1),  -- 'modulaire'
    (@id_new, 5);  -- 'classe temporaire'

  -- Étape 3 : log de succès
  INSERT INTO log_technique(action, detail, id_annonce, statut)
  VALUES('TX_INSERT_OK', 'Annonce + mots-clés insérés', @id_new, 'OK');

COMMIT;


-- ============================================================
-- SCÉNARIO 2 : Insertion en lot via procédure
-- Si une erreur fatale survient dans traiter_lot(),
-- le handler EXIT déclenche ROLLBACK → aucun enregistrement persisté
-- ============================================================

CREATE TEMPORARY TABLE IF NOT EXISTS tmp_lot (
  id_ext       VARCHAR(100),
  source       VARCHAR(100),
  titre        VARCHAR(255),
  resume       TEXT,
  acheteur     VARCHAR(255),
  localisation VARCHAR(150),
  budget       DECIMAL(15,2),
  date_pub     DATETIME,
  date_limite  DATETIME,
  lien         TEXT
);

INSERT INTO tmp_lot VALUES
  ('BOAMP-L01','BOAMP','Base vie chantier A89',NULL,
   'Autoroutes du Sud','Rhône (69)',85000,'2025-06-03','2025-08-01','https://boamp.fr/L01'),
  ('TED-L02','TED','Extension préfab CHU Toulouse',NULL,
   'CHU de Toulouse','Haute-Garonne (31)',920000,'2025-06-05','2025-07-25','https://ted.eu/L02'),
  ('PLACE-L03','PLACE','Classe modulaire collège Nantes',NULL,
   'Nantes Métropole','Loire-Atlantique (44)',210000,'2025-06-07','2025-09-01','https://place.fr/L03');

CALL traiter_lot(@nb_ok, @nb_err);

SELECT
  @nb_ok    AS annonces_inserees,
  @nb_err   AS erreurs;


-- ============================================================
-- SCÉNARIO 3 : Mise à jour de statut avec rollback sur erreur
-- Un responsable qualifie manuellement un marché.
-- Si la mise à jour échoue, aucun changement n'est appliqué.
-- ============================================================

START TRANSACTION;

  UPDATE annonce
  SET statut = 'QUALIFIED'
  WHERE id_annonce = 1
    AND statut = 'NEW';

  -- Vérification : la mise à jour a bien eu lieu
  IF ROW_COUNT() = 0 THEN
    -- Aucune ligne modifiée → incohérence métier → on annule
    ROLLBACK;
    INSERT INTO log_technique(action, detail, statut)
    VALUES('QUALIFY_FAILED',
           'id_annonce=1 — statut déjà != NEW ou annonce inexistante',
           'WARN');
  ELSE
    INSERT INTO log_technique(action, detail, id_annonce, statut)
    VALUES('QUALIFY_OK', 'Statut passé à QUALIFIED', 1, 'OK');
    COMMIT;
  END IF;


-- ============================================================
-- SCÉNARIO 4 : Purge planifiée avec journalisation
-- Maintenance mensuelle : suppression des annonces IGNORED
-- de plus de 6 mois + log de l'opération
-- ============================================================

START TRANSACTION;

  DELETE FROM annonce
  WHERE statut = 'IGNORED'
    AND cree_le < DATE_SUB(NOW(), INTERVAL 6 MONTH);

  SET @nb_purge = ROW_COUNT();

  INSERT INTO log_technique(action, detail, statut)
  VALUES('PURGE_IGNORED',
         CONCAT(@nb_purge, ' annonce(s) IGNORED supprimée(s) (> 6 mois)'),
         'OK');

COMMIT;
