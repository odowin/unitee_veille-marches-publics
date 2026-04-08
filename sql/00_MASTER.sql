-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  00_MASTER.sql
--  Script principal — exécute tous les fichiers dans l'ordre
-- ============================================================
--
--  Ordre d'exécution recommandé :
--
--  1. 01_DDL_schema.sql       → Création de la base et des tables
--  2. 02_DDL_fonctions.sql    → Fonctions SQL (jours_restants, calcul_score, niveau_score)
--  3. 03_DDL_procedures.sql   → Procédures stockées + EVENT
--  4. 04_DDL_triggers.sql     → Triggers (BEFORE/AFTER)
--  5. 05_transactions.sql     → Scénarios transactionnels (lecture/test)
--  6. 06_DML_donnees_test.sql → Données fictives de test
--  7. 07_dashboard_vues.sql   → Vues et requêtes analytiques
--  8. 08_sauvegarde.sql       → Vérifications post-restauration
--
--  Exécution en ligne de commande :
--    mysql -u root -p < 00_MASTER.sql
--
--  Ou fichier par fichier :
--    mysql -u root -p < 01_DDL_schema.sql
--    mysql -u root -p veille_unitee < 02_DDL_fonctions.sql
--    ...
-- ============================================================

SOURCE 01_DDL_schema.sql;
SOURCE 02_DDL_fonctions.sql;
SOURCE 03_DDL_procedures.sql;
SOURCE 04_DDL_triggers.sql;
SOURCE 06_DML_donnees_test.sql;
SOURCE 07_dashboard_vues.sql;

-- Vérification finale
USE veille_unitee;
SELECT
  (SELECT COUNT(*) FROM annonce)        AS annonces,
  (SELECT COUNT(*) FROM log_technique)  AS logs,
  (SELECT COUNT(*) FROM notification)   AS notifications,
  (SELECT COUNT(*) FROM dashboard_stats) AS dashboard;
