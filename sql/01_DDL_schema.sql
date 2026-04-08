-- ============================================================
--  VEILLE MARCHÉS PUBLICS — UNITEE
--  01_DDL_schema.sql
--  Création de la base de données et de toutes les tables
-- ============================================================

CREATE DATABASE IF NOT EXISTS veille_unitee
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE veille_unitee;

-- ------------------------------------------------------------
-- TABLE : source
-- Référentiel des portails de publication (BOAMP, TED, PLACE…)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS source (
  id_source  INT          AUTO_INCREMENT PRIMARY KEY,
  nom        VARCHAR(100) NOT NULL,
  url_base   TEXT,
  actif      TINYINT(1)   NOT NULL DEFAULT 1,
  CONSTRAINT uc_source_nom UNIQUE (nom)
);

-- ------------------------------------------------------------
-- TABLE : acheteur
-- Organismes publics émetteurs des marchés
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS acheteur (
  id_acheteur INT          AUTO_INCREMENT PRIMARY KEY,
  nom         VARCHAR(255) NOT NULL,
  siret       VARCHAR(14),
  ville       VARCHAR(150),
  CONSTRAINT uc_acheteur_siret UNIQUE (siret)
);

-- ------------------------------------------------------------
-- TABLE : annonce
-- Table principale du système — cœur métier
-- Clé composite UNIQUE(id_source, id_externe) = déduplication
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS annonce (
  id_annonce   INT              AUTO_INCREMENT PRIMARY KEY,
  id_externe   VARCHAR(100)     NOT NULL,
  id_source    INT              NOT NULL,
  id_acheteur  INT,
  titre        VARCHAR(255)     NOT NULL,
  resume       TEXT,
  description  LONGTEXT,
  localisation VARCHAR(150),
  departement  VARCHAR(3),
  date_pub     DATETIME,
  date_limite  DATETIME,
  budget       DECIMAL(15,2),
  lien         TEXT,
  statut       ENUM('NEW','QUALIFIED','IGNORED','RESPONDED') NOT NULL DEFAULT 'NEW',
  score        FLOAT            NOT NULL DEFAULT 0,
  niveau       VARCHAR(10)      NOT NULL DEFAULT 'FAIBLE',
  cree_le      DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
  modifie_le   DATETIME         ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT uc_source_externe UNIQUE (id_source, id_externe),
  FOREIGN KEY (id_source)   REFERENCES source(id_source),
  FOREIGN KEY (id_acheteur) REFERENCES acheteur(id_acheteur),
  INDEX idx_statut      (statut),
  INDEX idx_score       (score),
  INDEX idx_date_limite (date_limite),
  INDEX idx_date_pub    (date_pub),
  INDEX idx_departement (departement)
);

-- ------------------------------------------------------------
-- TABLE : mot_cle
-- Mots-clés métier extraits automatiquement
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS mot_cle (
  id_mot_cle INT          AUTO_INCREMENT PRIMARY KEY,
  mot        VARCHAR(100) NOT NULL,
  poids      INT          NOT NULL DEFAULT 1,
  CONSTRAINT uc_mot UNIQUE (mot)
);

-- ------------------------------------------------------------
-- TABLE : annonce_mot_cle
-- Table de liaison N:N entre annonce et mot_cle
-- Clé primaire composite = identifiant unique de la relation
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS annonce_mot_cle (
  id_annonce INT NOT NULL,
  id_mot_cle INT NOT NULL,
  PRIMARY KEY (id_annonce, id_mot_cle),
  FOREIGN KEY (id_annonce) REFERENCES annonce(id_annonce) ON DELETE CASCADE,
  FOREIGN KEY (id_mot_cle) REFERENCES mot_cle(id_mot_cle)
);

-- ------------------------------------------------------------
-- TABLE : notification
-- Alertes générées pour les marchés à score élevé
-- Découplage génération / envoi
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notification (
  id_notif   INT  AUTO_INCREMENT PRIMARY KEY,
  id_annonce INT  NOT NULL,
  type       ENUM('EMAIL','PUSH','INTERNE') NOT NULL DEFAULT 'EMAIL',
  message    TEXT,
  envoye     TINYINT(1) NOT NULL DEFAULT 0,
  cree_le    DATETIME   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (id_annonce) REFERENCES annonce(id_annonce)
);

-- ------------------------------------------------------------
-- TABLE : log_technique
-- Traçabilité complète de toutes les opérations SQL
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS log_technique (
  id_log     INT          AUTO_INCREMENT PRIMARY KEY,
  action     VARCHAR(100) NOT NULL,
  detail     TEXT,
  id_annonce INT,
  statut     ENUM('OK','ERREUR','WARN') NOT NULL DEFAULT 'OK',
  cree_le    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_log_action (action),
  INDEX idx_log_statut (statut),
  INDEX idx_log_date   (cree_le)
);

-- ------------------------------------------------------------
-- TABLE : dashboard_stats
-- Agrégats pré-calculés pour l'alimentation du tableau de bord
-- Évite des GROUP BY lourds à chaque affichage
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dashboard_stats (
  id_stat       INT          AUTO_INCREMENT PRIMARY KEY,
  periode       DATE         NOT NULL,
  nb_detectees  INT          NOT NULL DEFAULT 0,
  nb_qualifiees INT          NOT NULL DEFAULT 0,
  nb_elevees    INT          NOT NULL DEFAULT 0,
  nb_ignorees   INT          NOT NULL DEFAULT 0,
  budget_moyen  DECIMAL(15,2),
  score_moyen   FLOAT,
  refresh_le    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uc_periode UNIQUE (periode)
);
