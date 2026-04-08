-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  06_DML_donnees_test.sql
--  Données fictives pour tests et démonstrations
-- ============================================================

USE veille_unitee;

-- ------------------------------------------------------------
-- Référentiels : sources et acheteurs
-- ------------------------------------------------------------
INSERT INTO source (nom, url_base) VALUES
  ('BOAMP',  'https://www.boamp.fr'),
  ('TED',    'https://ted.europa.eu'),
  ('PLACE',  'https://www.marches-publics.gouv.fr'),
  ('MEGALIS','https://www.megalisbretagne.org');

INSERT INTO acheteur (nom, siret, ville) VALUES
  ('Mairie de Bordeaux',        '21330000100013', 'Bordeaux'),
  ('Métropole de Lyon',         '20005810800012', 'Lyon'),
  ('CHU de Toulouse',           '26310001000014', 'Toulouse'),
  ('Commune de Rennes',         '21350238500015', 'Rennes'),
  ('Conseil Départemental 31',  '22310001300013', 'Toulouse');

-- ------------------------------------------------------------
-- Mots-clés métier
-- ------------------------------------------------------------
INSERT INTO mot_cle (mot, poids) VALUES
  ('modulaire',         3),
  ('préfabriqué',       3),
  ('assemblage rapide', 2),
  ('base vie',          2),
  ('classe temporaire', 2),
  ('structure légère',  1),
  ('bâtiment démontable', 2),
  ('préfab',            2);

-- ------------------------------------------------------------
-- Annonces via procédure inserer_annonce()
-- La procédure gère : création source/acheteur, score, log
-- ------------------------------------------------------------

-- Annonce 1 : score faible (budget moyen, pas de mots-clés encore)
CALL inserer_annonce(
  'BOAMP-2025-001', 'BOAMP',
  'Classes modulaires — école primaire Victor Hugo Bordeaux',
  'Fourniture et pose de 4 salles de classe modulaires préfabriquées',
  'Mairie de Bordeaux', 'Gironde (33)',
  320000, '2025-06-01', DATE_ADD(NOW(), INTERVAL 90 DAY),
  'https://www.boamp.fr/avis/detail/BOAMP-2025-001'
);

-- Annonce 2 : budget élevé
CALL inserer_annonce(
  'TED-2025-042', 'TED',
  'Extension préfabriquée aile nord — CHU Toulouse',
  'Extension rapide capacité hospitalière, structure légère démontable',
  'CHU de Toulouse', 'Haute-Garonne (31)',
  920000, '2025-06-05', DATE_ADD(NOW(), INTERVAL 30 DAY),
  'https://ted.europa.eu/avis/TED-2025-042'
);

-- Annonce 3 : budget faible, délai court
CALL inserer_annonce(
  'PLACE-2025-018', 'PLACE',
  'Base vie de chantier — contournement A89 Lyon',
  'Livraison et installation d''une base vie temporaire',
  'Métropole de Lyon', 'Rhône (69)',
  85000, '2025-06-03', DATE_ADD(NOW(), INTERVAL 45 DAY),
  'https://www.marches-publics.gouv.fr/PLACE-2025-018'
);

-- Annonce 4 : test doublon (doit générer WARN dans log_technique)
CALL inserer_annonce(
  'BOAMP-2025-001', 'BOAMP',
  'Classes modulaires Bordeaux DOUBLON',
  NULL, NULL, NULL,
  NULL, NULL, NULL, NULL
);

-- Annonce 5 : via source MEGALIS, budget très élevé
CALL inserer_annonce(
  'MEGALIS-2025-007', 'MEGALIS',
  'Bâtiments modulaires — nouveau quartier Rennes Eurorennes',
  'Construction de 12 unités modulaires pour accueil temporaire',
  'Commune de Rennes', 'Ille-et-Vilaine (35)',
  1450000, '2025-06-10', DATE_ADD(NOW(), INTERVAL 60 DAY),
  'https://www.megalisbretagne.org/MEGALIS-2025-007'
);

-- ------------------------------------------------------------
-- Association des mots-clés
-- Déclenche le trigger trg_annonce_mot_cle_after_ins
-- → recalcul automatique du score pour chaque annonce
-- ------------------------------------------------------------

-- Annonce 1 : modulaire + classe temporaire
INSERT INTO annonce_mot_cle (id_annonce, id_mot_cle) VALUES
  (1, 1), -- modulaire
  (1, 5); -- classe temporaire

-- Annonce 2 : préfabriqué + structure légère + bâtiment démontable
INSERT INTO annonce_mot_cle (id_annonce, id_mot_cle) VALUES
  (2, 2), -- préfabriqué
  (2, 6), -- structure légère
  (2, 7); -- bâtiment démontable

-- Annonce 3 : base vie
INSERT INTO annonce_mot_cle (id_annonce, id_mot_cle) VALUES
  (3, 4); -- base vie

-- Annonce 5 : modulaire + préfabriqué + assemblage rapide
INSERT INTO annonce_mot_cle (id_annonce, id_mot_cle) VALUES
  (5, 1), -- modulaire
  (5, 2), -- préfabriqué
  (5, 3); -- assemblage rapide

-- ------------------------------------------------------------
-- Simulation de mise à jour de statut
-- Déclenche trg_annonce_after_upd → log dans log_technique
-- ------------------------------------------------------------
UPDATE annonce SET statut = 'QUALIFIED' WHERE id_annonce = 2;
UPDATE annonce SET statut = 'IGNORED'   WHERE id_annonce = 3;

-- ------------------------------------------------------------
-- Rafraîchissement du dashboard
-- ------------------------------------------------------------
CALL rafraichir_dashboard();

-- ------------------------------------------------------------
-- Vérifications
-- ------------------------------------------------------------
SELECT 'Annonces' AS table_name, COUNT(*) AS nb FROM annonce
UNION ALL
SELECT 'Logs',          COUNT(*) FROM log_technique
UNION ALL
SELECT 'Notifications', COUNT(*) FROM notification
UNION ALL
SELECT 'Dashboard',     COUNT(*) FROM dashboard_stats;
