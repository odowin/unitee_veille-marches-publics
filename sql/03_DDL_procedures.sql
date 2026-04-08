-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  03_DDL_procedures.sql
--  Procédures stockées
-- ============================================================

USE veille_unitee;

DELIMITER $$

-- ------------------------------------------------------------
-- PROCÉDURE : inserer_annonce
-- Point d'entrée principal du système.
-- Gère : déduplication, création source/acheteur à la volée,
--        calcul du score, journalisation.
-- Ne lève jamais d'erreur fatale : tout échec est tracé.
-- ------------------------------------------------------------
DROP PROCEDURE IF EXISTS inserer_annonce$$
CREATE PROCEDURE inserer_annonce(
  IN p_id_externe   VARCHAR(100),
  IN p_source_nom   VARCHAR(100),
  IN p_titre        VARCHAR(255),
  IN p_resume       TEXT,
  IN p_acheteur     VARCHAR(255),
  IN p_localisation VARCHAR(150),
  IN p_budget       DECIMAL(15,2),
  IN p_date_pub     DATETIME,
  IN p_date_limite  DATETIME,
  IN p_lien         TEXT
)
BEGIN
  DECLARE v_id_source   INT     DEFAULT NULL;
  DECLARE v_id_acheteur INT     DEFAULT NULL;
  DECLARE v_score       FLOAT   DEFAULT 0;
  DECLARE v_niveau      VARCHAR(10);
  DECLARE v_jours       INT;
  DECLARE v_new_id      INT     DEFAULT 0;

  -- Handler : toute erreur SQL est loguée et ignorée
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    INSERT INTO log_technique(action, detail, statut)
    VALUES('INSERT_ANNONCE',
           CONCAT('ERREUR fatale — id_ext=', IFNULL(p_id_externe,'NULL'),
                  ' source=', IFNULL(p_source_nom,'NULL')),
           'ERREUR');

  -- 1. Récupérer ou créer la source
  SELECT id_source INTO v_id_source
  FROM source WHERE nom = p_source_nom LIMIT 1;

  IF v_id_source IS NULL THEN
    INSERT INTO source(nom) VALUES(p_source_nom);
    SET v_id_source = LAST_INSERT_ID();
  END IF;

  -- 2. Récupérer ou créer l'acheteur (si fourni)
  IF p_acheteur IS NOT NULL AND p_acheteur != '' THEN
    SELECT id_acheteur INTO v_id_acheteur
    FROM acheteur WHERE nom = p_acheteur LIMIT 1;
    IF v_id_acheteur IS NULL THEN
      INSERT INTO acheteur(nom) VALUES(p_acheteur);
      SET v_id_acheteur = LAST_INSERT_ID();
    END IF;
  END IF;

  -- 3. Calcul du score initial (0 mots-clés : sera recalculé par trigger)
  SET v_jours  = jours_restants(p_date_limite);
  SET v_score  = calcul_score(p_budget, 0, v_jours);
  SET v_niveau = niveau_score(v_score);

  -- 4. Insertion avec gestion du doublon (INSERT IGNORE sur clé composite)
  INSERT IGNORE INTO annonce
    (id_externe, id_source, id_acheteur, titre, resume,
     localisation, budget, date_pub, date_limite, lien, score, niveau)
  VALUES
    (p_id_externe, v_id_source, v_id_acheteur, TRIM(p_titre), p_resume,
     p_localisation, p_budget, p_date_pub, p_date_limite, p_lien, v_score, v_niveau);

  SET v_new_id = LAST_INSERT_ID();

  -- 5. Journalisation selon résultat
  IF v_new_id > 0 THEN
    INSERT INTO log_technique(action, detail, id_annonce, statut)
    VALUES('INSERT_ANNONCE',
           CONCAT('source=', p_source_nom, ' | score=', v_score, ' | niveau=', v_niveau),
           v_new_id, 'OK');
  ELSE
    INSERT INTO log_technique(action, detail, statut)
    VALUES('DOUBLON_IGNORE',
           CONCAT('id_ext=', p_id_externe, ' | source=', p_source_nom),
           'WARN');
  END IF;

END$$


-- ------------------------------------------------------------
-- PROCÉDURE : traiter_lot
-- Traite un lot d'annonces depuis une table temporaire tmp_lot.
-- Atomique : si une erreur fatale survient, tout le lot est annulé.
--
-- Pré-requis : créer tmp_lot avant l'appel :
--   CREATE TEMPORARY TABLE tmp_lot (
--     id_ext VARCHAR(100), source VARCHAR(100), titre VARCHAR(255),
--     resume TEXT, acheteur VARCHAR(255), localisation VARCHAR(150),
--     budget DECIMAL(15,2), date_pub DATETIME, date_limite DATETIME, lien TEXT
--   );
-- ------------------------------------------------------------
DROP PROCEDURE IF EXISTS traiter_lot$$
CREATE PROCEDURE traiter_lot(
  OUT p_nb_ok     INT,
  OUT p_nb_erreur INT
)
BEGIN
  DECLARE v_done      INT          DEFAULT 0;
  DECLARE v_id_ext    VARCHAR(100);
  DECLARE v_source    VARCHAR(100);
  DECLARE v_titre     VARCHAR(255);
  DECLARE v_resume    TEXT;
  DECLARE v_acheteur  VARCHAR(255);
  DECLARE v_loc       VARCHAR(150);
  DECLARE v_budget    DECIMAL(15,2);
  DECLARE v_dpub      DATETIME;
  DECLARE v_dlim      DATETIME;
  DECLARE v_lien      TEXT;

  DECLARE cur CURSOR FOR
    SELECT id_ext, source, titre, resume, acheteur,
           localisation, budget, date_pub, date_limite, lien
    FROM tmp_lot;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  -- Handler fatal : rollback complet du lot
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    INSERT INTO log_technique(action, detail, statut)
    VALUES('TRAITER_LOT', 'ERREUR FATALE — rollback complet du lot', 'ERREUR');
    SET p_nb_ok     = 0;
    SET p_nb_erreur = -1;
  END;

  SET p_nb_ok = 0;
  SET p_nb_erreur = 0;

  START TRANSACTION;

  OPEN cur;
  boucle: LOOP
    FETCH cur INTO v_id_ext, v_source, v_titre, v_resume, v_acheteur,
                   v_loc, v_budget, v_dpub, v_dlim, v_lien;
    IF v_done THEN LEAVE boucle; END IF;

    CALL inserer_annonce(
      v_id_ext, v_source, v_titre, v_resume,
      v_acheteur, v_loc, v_budget, v_dpub, v_dlim, v_lien
    );

    SET p_nb_ok = p_nb_ok + 1;
  END LOOP;
  CLOSE cur;

  COMMIT;

  INSERT INTO log_technique(action, detail, statut)
  VALUES('TRAITER_LOT',
         CONCAT(p_nb_ok, ' annonce(s) traitée(s) avec succès'),
         'OK');
END$$


-- ------------------------------------------------------------
-- PROCÉDURE : rafraichir_dashboard
-- Recalcule les agrégats quotidiens dans dashboard_stats.
-- Conçue pour être appelée par un EVENT MySQL à 03h00 chaque jour.
-- ------------------------------------------------------------
DROP PROCEDURE IF EXISTS rafraichir_dashboard$$
CREATE PROCEDURE rafraichir_dashboard()
BEGIN
  DECLARE v_periode DATE DEFAULT CURDATE();

  INSERT INTO dashboard_stats
    (periode, nb_detectees, nb_qualifiees, nb_elevees, nb_ignorees,
     budget_moyen, score_moyen, refresh_le)
  SELECT
    CURDATE(),
    COUNT(*),
    SUM(CASE WHEN statut  = 'QUALIFIED' THEN 1 ELSE 0 END),
    SUM(CASE WHEN niveau  = 'ÉLEVÉ'     THEN 1 ELSE 0 END),
    SUM(CASE WHEN statut  = 'IGNORED'   THEN 1 ELSE 0 END),
    AVG(budget),
    AVG(score),
    NOW()
  FROM annonce
  WHERE DATE(cree_le) = CURDATE()
  ON DUPLICATE KEY UPDATE
    nb_detectees  = VALUES(nb_detectees),
    nb_qualifiees = VALUES(nb_qualifiees),
    nb_elevees    = VALUES(nb_elevees),
    nb_ignorees   = VALUES(nb_ignorees),
    budget_moyen  = VALUES(budget_moyen),
    score_moyen   = VALUES(score_moyen),
    refresh_le    = NOW();

  INSERT INTO log_technique(action, detail, statut)
  VALUES('DASHBOARD_REFRESH',
         CONCAT('Agrégats recalculés pour la période : ', v_periode),
         'OK');
END$$


-- ------------------------------------------------------------
-- PROCÉDURE : purger_logs
-- Supprime les lignes de log plus anciennes que N jours.
-- Exemple : CALL purger_logs(90);
-- ------------------------------------------------------------
DROP PROCEDURE IF EXISTS purger_logs$$
CREATE PROCEDURE purger_logs(IN p_jours_retention INT)
BEGIN
  DECLARE v_nb INT DEFAULT 0;

  DELETE FROM log_technique
  WHERE cree_le < DATE_SUB(NOW(), INTERVAL p_jours_retention DAY);

  SET v_nb = ROW_COUNT();

  INSERT INTO log_technique(action, detail, statut)
  VALUES('PURGE_LOGS',
         CONCAT(v_nb, ' ligne(s) supprimée(s) | rétention=', p_jours_retention, 'j'),
         'OK');
END$$

DELIMITER ;


-- ------------------------------------------------------------
-- EVENT : rafraîchissement automatique du dashboard
-- S'exécute chaque nuit à 03h00
-- Nécessite : SET GLOBAL event_scheduler = ON;
-- ------------------------------------------------------------
DROP EVENT IF EXISTS evt_dashboard_refresh;
CREATE EVENT IF NOT EXISTS evt_dashboard_refresh
  ON SCHEDULE EVERY 1 DAY
  STARTS (TIMESTAMP(CURDATE(), '03:00:00'))
  DO CALL rafraichir_dashboard();
