-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  07_dashboard_vues.sql
--  Vues et requêtes analytiques pour le tableau de bord
-- ============================================================

USE veille_unitee;

-- ------------------------------------------------------------
-- VUE PRINCIPALE : v_dashboard
-- Consolidation de toutes les colonnes utiles au pilotage
-- Utilisée par l'outil BI (Looker Studio, Metabase, etc.)
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW v_dashboard AS
SELECT
  a.id_annonce,
  a.titre,
  s.nom                           AS source,
  ac.nom                          AS acheteur,
  a.localisation,
  a.departement,
  a.budget,
  a.score,
  a.niveau,
  a.statut,
  a.date_pub,
  a.date_limite,
  jours_restants(a.date_limite)   AS jours_restants,
  COUNT(amk.id_mot_cle)           AS nb_mots_cles,
  a.cree_le
FROM annonce a
LEFT JOIN source           s   ON a.id_source   = s.id_source
LEFT JOIN acheteur         ac  ON a.id_acheteur = ac.id_acheteur
LEFT JOIN annonce_mot_cle  amk ON a.id_annonce  = amk.id_annonce
GROUP BY
  a.id_annonce, a.titre, s.nom, ac.nom, a.localisation,
  a.departement, a.budget, a.score, a.niveau, a.statut,
  a.date_pub, a.date_limite, a.cree_le;


-- ------------------------------------------------------------
-- KPI 1 : Volume global de marchés détectés
-- ------------------------------------------------------------
SELECT
  COUNT(*)                                                          AS total_annonces,
  SUM(CASE WHEN DATE(cree_le) = CURDATE()  THEN 1 ELSE 0 END)     AS nouvelles_aujourd_hui,
  SUM(CASE WHEN date_limite < NOW()        THEN 1 ELSE 0 END)     AS expirees,
  SUM(CASE WHEN statut = 'RESPONDED'       THEN 1 ELSE 0 END)     AS repondues
FROM annonce;


-- ------------------------------------------------------------
-- KPI 2 : Marchés pertinents et taux de pertinence
-- ------------------------------------------------------------
SELECT
  COUNT(*)                                                              AS total,
  SUM(CASE WHEN score >= 100                   THEN 1 ELSE 0 END)      AS nb_eleves,
  SUM(CASE WHEN score >= 50 AND score < 100    THEN 1 ELSE 0 END)      AS nb_moyens,
  SUM(CASE WHEN score < 50                     THEN 1 ELSE 0 END)      AS nb_faibles,
  ROUND(100.0 * SUM(CASE WHEN score >= 50 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0), 1)                                       AS taux_pertinence_pct
FROM annonce;


-- ------------------------------------------------------------
-- KPI 3 : Répartition par niveau de priorité (camembert)
-- ------------------------------------------------------------
SELECT
  niveau,
  COUNT(*)                                                    AS nb,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER(), 1)          AS pct
FROM annonce
GROUP BY niveau
ORDER BY nb DESC;


-- ------------------------------------------------------------
-- KPI 4 : Évolution temporelle des détections (courbe 30 jours)
-- ------------------------------------------------------------
SELECT
  DATE(cree_le)                                                   AS jour,
  COUNT(*)                                                        AS nb_detectees,
  ROUND(AVG(score), 1)                                            AS score_moyen,
  SUM(CASE WHEN niveau = 'ÉLEVÉ' THEN 1 ELSE 0 END)              AS nb_elevees
FROM annonce
WHERE cree_le >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
GROUP BY DATE(cree_le)
ORDER BY jour;


-- ------------------------------------------------------------
-- KPI 5 : Répartition géographique (top 15 départements)
-- ------------------------------------------------------------
SELECT
  IFNULL(departement, 'Non renseigné')  AS zone,
  COUNT(*)                               AS nb_annonces,
  ROUND(AVG(budget), 0)                  AS budget_moyen,
  ROUND(AVG(score), 1)                   AS score_moyen
FROM annonce
GROUP BY departement
ORDER BY nb_annonces DESC
LIMIT 15;


-- ------------------------------------------------------------
-- KPI 6 : Top sources par volume et qualité
-- ------------------------------------------------------------
SELECT
  s.nom                                                AS source,
  COUNT(a.id_annonce)                                  AS nb_annonces,
  ROUND(AVG(a.score), 1)                               AS score_moyen,
  SUM(CASE WHEN a.niveau = 'ÉLEVÉ' THEN 1 ELSE 0 END) AS nb_elevees
FROM source s
LEFT JOIN annonce a ON s.id_source = a.id_source
GROUP BY s.id_source, s.nom
ORDER BY nb_annonces DESC;


-- ------------------------------------------------------------
-- KPI 7 : Annonces prioritaires avec délai critique (< 14 jours)
-- ------------------------------------------------------------
SELECT
  a.titre,
  s.nom                               AS source,
  a.budget,
  a.score,
  jours_restants(a.date_limite)       AS jours_restants,
  a.date_limite
FROM annonce a
JOIN source s ON a.id_source = s.id_source
WHERE a.statut = 'NEW'
  AND a.score  >= 50
  AND jours_restants(a.date_limite) BETWEEN 0 AND 14
ORDER BY a.score DESC, a.date_limite ASC;


-- ------------------------------------------------------------
-- VUE : v_logs_recents
-- Supervision technique — 100 dernières opérations
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW v_logs_recents AS
SELECT
  l.id_log,
  l.action,
  l.detail,
  l.id_annonce,
  a.titre         AS annonce_titre,
  l.statut,
  l.cree_le
FROM log_technique l
LEFT JOIN annonce a ON l.id_annonce = a.id_annonce
ORDER BY l.cree_le DESC
LIMIT 100;


-- ------------------------------------------------------------
-- VUE : v_notifications_pending
-- Notifications en attente d'envoi
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW v_notifications_pending AS
SELECT
  n.id_notif,
  n.type,
  n.message,
  a.titre,
  a.score,
  a.date_limite,
  n.cree_le
FROM notification n
JOIN annonce a ON n.id_annonce = a.id_annonce
WHERE n.envoye = 0
ORDER BY a.score DESC, n.cree_le ASC;
