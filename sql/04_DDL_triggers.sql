-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  04_DDL_triggers.sql
--  Triggers : contrôle, traçabilité, automatisation
-- ============================================================

USE veille_unitee;

DELIMITER $$

-- ------------------------------------------------------------
-- TRIGGER : trg_annonce_before_ins
-- BEFORE INSERT sur annonce
-- Rôle : normaliser les données avant écriture
--   - Trim du titre
--   - Statut par défaut si invalide
--   - Niveau synchronisé avec le score fourni
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_annonce_before_ins$$
CREATE TRIGGER trg_annonce_before_ins
BEFORE INSERT ON annonce
FOR EACH ROW
BEGIN
  -- Nettoyage du titre
  SET NEW.titre = TRIM(NEW.titre);

  -- Statut par défaut si absent ou invalide
  IF NEW.statut NOT IN ('NEW','QUALIFIED','IGNORED','RESPONDED') THEN
    SET NEW.statut = 'NEW';
  END IF;

  -- Niveau cohérent avec le score initial fourni
  SET NEW.niveau = niveau_score(NEW.score);
END$$


-- ------------------------------------------------------------
-- TRIGGER : trg_annonce_after_ins
-- AFTER INSERT sur annonce
-- Rôle : générer automatiquement une notification EMAIL
--        si le score de l'annonce est critique (>= 100)
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_annonce_after_ins$$
CREATE TRIGGER trg_annonce_after_ins
AFTER INSERT ON annonce
FOR EACH ROW
BEGIN
  IF NEW.score >= 100 THEN
    INSERT INTO notification(id_annonce, type, message)
    VALUES(
      NEW.id_annonce,
      'EMAIL',
      CONCAT(
        '[ALERTE ÉLEVÉE] ', NEW.titre,
        ' | Score : ', NEW.score,
        ' | Budget : ', IFNULL(NEW.budget, 'N/A'),
        ' € | Délai : ', jours_restants(NEW.date_limite), ' jours'
      )
    );
  END IF;
END$$


-- ------------------------------------------------------------
-- TRIGGER : trg_annonce_after_upd
-- AFTER UPDATE sur annonce
-- Rôle :
--   1. Tracer chaque changement de statut dans log_technique
--   2. Re-synchroniser le niveau si le score a changé
--      (NOTE : le SET NEW dans un AFTER trigger n'est pas possible
--       en MySQL ; la mise à jour du niveau se fait via UPDATE séparé
--       ou via la procédure appelante — voir commentaire ci-dessous)
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_annonce_after_upd$$
CREATE TRIGGER trg_annonce_after_upd
AFTER UPDATE ON annonce
FOR EACH ROW
BEGIN
  -- Trace du changement de statut
  IF OLD.statut <> NEW.statut THEN
    INSERT INTO log_technique(action, detail, id_annonce, statut)
    VALUES(
      'STATUT_CHANGE',
      CONCAT(OLD.statut, ' → ', NEW.statut),
      NEW.id_annonce,
      'OK'
    );
  END IF;

  -- Trace du changement de score (si recalcul externe)
  IF OLD.score <> NEW.score THEN
    INSERT INTO log_technique(action, detail, id_annonce, statut)
    VALUES(
      'SCORE_CHANGE',
      CONCAT('score: ', OLD.score, ' → ', NEW.score,
             ' | niveau: ', OLD.niveau, ' → ', NEW.niveau),
      NEW.id_annonce,
      'OK'
    );
  END IF;
END$$


-- ------------------------------------------------------------
-- TRIGGER : trg_annonce_mot_cle_after_ins
-- AFTER INSERT sur annonce_mot_cle
-- Rôle : recalculer le score de l'annonce chaque fois qu'un
--        mot-clé lui est associé (scoring dynamique)
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_annonce_mot_cle_after_ins$$
CREATE TRIGGER trg_annonce_mot_cle_after_ins
AFTER INSERT ON annonce_mot_cle
FOR EACH ROW
BEGIN
  DECLARE v_nb_mots   INT;
  DECLARE v_budget    DECIMAL(15,2);
  DECLARE v_date_lim  DATETIME;
  DECLARE v_new_score FLOAT;
  DECLARE v_new_niv   VARCHAR(10);

  -- Compter les mots-clés actuels de l'annonce
  SELECT COUNT(*) INTO v_nb_mots
  FROM annonce_mot_cle
  WHERE id_annonce = NEW.id_annonce;

  -- Récupérer budget et date limite
  SELECT budget, date_limite INTO v_budget, v_date_lim
  FROM annonce
  WHERE id_annonce = NEW.id_annonce;

  -- Recalcul du score
  SET v_new_score = calcul_score(v_budget, v_nb_mots, jours_restants(v_date_lim));
  SET v_new_niv   = niveau_score(v_new_score);

  -- Mise à jour de l'annonce
  UPDATE annonce
  SET score  = v_new_score,
      niveau = v_new_niv
  WHERE id_annonce = NEW.id_annonce;
END$$

DELIMITER ;
