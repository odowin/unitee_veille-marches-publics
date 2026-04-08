-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  02_DDL_fonctions.sql
--  Fonctions SQL métier
-- ============================================================

USE veille_unitee;

-- ------------------------------------------------------------
-- FONCTION : jours_restants
-- Calcule le nombre de jours entre maintenant et la date limite
-- Retourne -1 si la date est NULL
-- Retourne une valeur négative si l'annonce est expirée
-- ------------------------------------------------------------
DELIMITER $$

DROP FUNCTION IF EXISTS jours_restants$$
CREATE FUNCTION jours_restants(p_date_limite DATETIME)
RETURNS INT
DETERMINISTIC
BEGIN
  IF p_date_limite IS NULL THEN
    RETURN -1;
  END IF;
  RETURN DATEDIFF(p_date_limite, NOW());
END$$

-- ------------------------------------------------------------
-- FONCTION : calcul_score
-- Calcule le score de pertinence d'une annonce (0 à 100+)
--
-- Critères :
--   - Budget estimatif     : 0 à 40 pts
--   - Nb mots-clés détectés: 0 à 40 pts (10 pts/mot, max 4)
--   - Urgence (jours rest.): 0 à 20 pts
--
-- Cas limites :
--   - budget NULL          → critère budget = 0
--   - jours_restants <= 0  → annonce expirée, score = 0
-- ------------------------------------------------------------
DROP FUNCTION IF EXISTS calcul_score$$
CREATE FUNCTION calcul_score(
  p_budget         DECIMAL(15,2),
  p_nb_mots_cles   INT,
  p_jours_restants INT
)
RETURNS FLOAT
DETERMINISTIC
BEGIN
  DECLARE v_score FLOAT DEFAULT 0;

  -- Annonce expirée : score nul
  IF p_jours_restants <= 0 THEN
    RETURN 0;
  END IF;

  -- Critère 1 : Budget (max 40 pts)
  IF p_budget IS NOT NULL THEN
    IF    p_budget >= 1000000 THEN SET v_score = v_score + 40;
    ELSEIF p_budget >= 500000 THEN SET v_score = v_score + 30;
    ELSEIF p_budget >= 100000 THEN SET v_score = v_score + 20;
    ELSE                           SET v_score = v_score + 10;
    END IF;
  END IF;

  -- Critère 2 : Mots-clés métier (max 40 pts, 10 pts/mot)
  SET v_score = v_score + LEAST(p_nb_mots_cles * 10, 40);

  -- Critère 3 : Urgence (max 20 pts)
  IF    p_jours_restants BETWEEN 1  AND 7  THEN SET v_score = v_score + 20;
  ELSEIF p_jours_restants BETWEEN 8  AND 21 THEN SET v_score = v_score + 10;
  END IF;

  RETURN v_score;
END$$

-- ------------------------------------------------------------
-- FONCTION : niveau_score
-- Traduit un score numérique en libellé lisible
--
-- Seuils :
--   score >= 100  → 'ÉLEVÉ'
--   score >= 50   → 'MOYEN'
--   score <  50   → 'FAIBLE'
--
-- Cas limites :
--   score NULL ou négatif → 'FAIBLE'
-- ------------------------------------------------------------
DROP FUNCTION IF EXISTS niveau_score$$
CREATE FUNCTION niveau_score(p_score FLOAT)
RETURNS VARCHAR(10)
DETERMINISTIC
BEGIN
  IF p_score IS NULL OR p_score < 0 THEN RETURN 'FAIBLE'; END IF;
  IF    p_score >= 100 THEN RETURN 'ÉLEVÉ';
  ELSEIF p_score >= 50 THEN RETURN 'MOYEN';
  ELSE                      RETURN 'FAIBLE';
  END IF;
END$$

DELIMITER ;
