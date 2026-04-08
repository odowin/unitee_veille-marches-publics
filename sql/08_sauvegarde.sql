-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  08_sauvegarde.sql
--  Stratégie de sauvegarde — scripts et vérifications
-- ============================================================

-- ------------------------------------------------------------
-- Ce fichier documente la stratégie de sauvegarde.
-- Les commandes bash sont en commentaires SQL.
-- Les vérifications post-restauration sont en SQL exécutable.
-- ------------------------------------------------------------

-- ============================================================
-- POLITIQUE DE RÉTENTION
-- ============================================================
--
--  Type              Fréquence          Rétention
--  ─────────────────────────────────────────────────────────
--  Dump complet      Quotidien 02h00    7 jours glissants
--  Dump structure    Hebdomadaire lundi 4 semaines
--  Binlog MySQL      Continu            72 heures
--  Archivage long    Mensuel            12 mois
--
-- ============================================================


-- ============================================================
-- SCRIPT BASH DE SAUVEGARDE AUTOMATISÉE
-- /opt/backup/backup_veille.sh
-- ============================================================
--
-- #!/bin/bash
-- DB_NAME='veille_unitee'
-- DB_USER='backup_user'
-- DB_PASS='[mot_de_passe_sécurisé]'
-- BACKUP_DIR='/opt/backup/dumps'
-- DATE=$(date +%Y%m%d_%H%M%S)
-- FILENAME="${BACKUP_DIR}/${DB_NAME}_${DATE}.sql.gz"
-- LOG_SQL='/opt/backup/backup_sql.log'
--
-- # Dump complet : données + structure + routines + triggers + events
-- mysqldump -u${DB_USER} -p${DB_PASS}  \
--     --single-transaction              \
--     --routines                        \
--     --triggers                        \
--     --events                          \
--     --databases ${DB_NAME}            \
--   | gzip > ${FILENAME}
--
-- if [ $? -eq 0 ]; then
--     echo "$(date) OK ${FILENAME}" >> ${LOG_SQL}
--
--     # Log dans la base MySQL elle-même
--     mysql -u${DB_USER} -p${DB_PASS} ${DB_NAME} -e \
--       "INSERT INTO log_technique(action,detail,statut)
--        VALUES('BACKUP_OK','${FILENAME}','OK');"
-- else
--     echo "$(date) ERREUR ${FILENAME}" >> ${LOG_SQL}
--     mysql -u${DB_USER} -p${DB_PASS} ${DB_NAME} -e \
--       "INSERT INTO log_technique(action,detail,statut)
--        VALUES('BACKUP_ERREUR','${FILENAME}','ERREUR');"
-- fi
--
-- # Rotation : suppression des dumps de plus de 7 jours
-- find ${BACKUP_DIR} -name '*.sql.gz' -mtime +7 -delete
--
-- # ─────────────────────────────────────────────
-- # CRONTAB (crontab -e)
-- # 0 2 * * *   /opt/backup/backup_veille.sh
-- # 0 2 * * 1   /opt/backup/backup_structure.sh  (hebdo, structure seule)
-- # ─────────────────────────────────────────────


-- ============================================================
-- SCRIPT DE RESTAURATION
-- ============================================================
--
-- # Décompresser et restaurer sur base de test
-- gunzip -c /opt/backup/dumps/veille_unitee_YYYYMMDD_HHMMSS.sql.gz \
--   | mysql -u root -p veille_test
--
-- # Vérifier que la base est complète (voir requêtes ci-dessous)


-- ============================================================
-- VÉRIFICATIONS POST-RESTAURATION (SQL exécutable)
-- ============================================================

-- 1. Vérifier que les objets avancés sont présents
SHOW PROCEDURE STATUS WHERE Db = DATABASE();
SHOW FUNCTION  STATUS WHERE Db = DATABASE();
SHOW TRIGGERS  FROM veille_unitee;
SHOW EVENTS    FROM veille_unitee;

-- 2. Contrôle d'intégrité des données
SELECT
  (SELECT COUNT(*) FROM annonce)          AS nb_annonces,
  (SELECT COUNT(*) FROM source)           AS nb_sources,
  (SELECT COUNT(*) FROM acheteur)         AS nb_acheteurs,
  (SELECT COUNT(*) FROM mot_cle)          AS nb_mots_cles,
  (SELECT COUNT(*) FROM annonce_mot_cle)  AS nb_liaisons,
  (SELECT COUNT(*) FROM log_technique)    AS nb_logs,
  (SELECT COUNT(*) FROM notification)     AS nb_notifs;

-- 3. Vérifier les contraintes d'intégrité référentielle
SELECT COUNT(*) AS orphelins_source
FROM annonce a
LEFT JOIN source s ON a.id_source = s.id_source
WHERE s.id_source IS NULL;

SELECT COUNT(*) AS orphelins_acheteur
FROM annonce_mot_cle amk
LEFT JOIN annonce a ON amk.id_annonce = a.id_annonce
WHERE a.id_annonce IS NULL;

-- 4. Test fonctionnel des procédures et fonctions
SELECT calcul_score(500000, 3, 10) AS score_test;   -- attendu : 60.0
SELECT niveau_score(60)            AS niveau_test;  -- attendu : 'MOYEN'
SELECT jours_restants(NULL)        AS jours_null;   -- attendu : -1

-- 5. Consulter l'historique des sauvegardes
SELECT action, detail, statut, cree_le
FROM log_technique
WHERE action IN ('BACKUP_OK','BACKUP_ERREUR')
ORDER BY cree_le DESC
LIMIT 20;
