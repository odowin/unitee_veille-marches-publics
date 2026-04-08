# Veille Marchés Publics — unitee

Système de veille automatisée des appels d'offres publics pour le secteur du bâtiment modulaire. Base de données relationnelle MySQL avec scoring de pertinence, déduplication, alertes automatiques et tableau de bord analytique.

> Étude de cas — SQL Avancé · M1 Data / Licence Pro

---

## Structure du projet

```
veille-marches-publics/
├── sql/
│   ├── 00_MASTER.sql            # Script principal (exécute tout dans l'ordre)
│   ├── 01_DDL_schema.sql        # Création de la base et des tables
│   ├── 02_DDL_fonctions.sql     # Fonctions SQL métier
│   ├── 03_DDL_procedures.sql    # Procédures stockées + EVENT
│   ├── 04_DDL_triggers.sql      # Triggers BEFORE / AFTER
│   ├── 05_transactions.sql      # Scénarios COMMIT / ROLLBACK
│   ├── 06_DML_donnees_test.sql  # Données fictives de test
│   ├── 07_dashboard_vues.sql    # Vues et requêtes analytiques (KPI)
│   └── 08_sauvegarde.sql        # Stratégie de sauvegarde + vérifications
└── MPD_dbdiagram.dbml           # Modèle physique → dbdiagram.io
```

---

## Schéma de la base

| Table | Rôle |
|---|---|
| `source` | Référentiel des portails (BOAMP, TED, PLACE…) |
| `acheteur` | Organismes publics émetteurs |
| `annonce` | Table principale — marchés collectés |
| `mot_cle` | Mots-clés métier extraits |
| `annonce_mot_cle` | Liaison N:N annonce ↔ mot_cle |
| `notification` | Alertes générées automatiquement |
| `log_technique` | Traçabilité complète des opérations |
| `dashboard_stats` | Agrégats pré-calculés pour le pilotage |

**Visualiser le MPD** : coller le contenu de `MPD_dbdiagram.dbml` sur [dbdiagram.io](https://dbdiagram.io/d)

---

## Fonctions SQL

| Fonction | Rôle |
|---|---|
| `calcul_score(budget, nb_mots_cles, jours_restants)` | Score de pertinence 0–100+ |
| `niveau_score(score)` | Interprétation : FAIBLE / MOYEN / ÉLEVÉ |
| `jours_restants(date_limite)` | Délai avant expiration de l'annonce |

---

## Procédures stockées

| Procédure | Rôle |
|---|---|
| `inserer_annonce(...)` | Intégration unitaire avec déduplication et scoring |
| `traiter_lot(OUT nb_ok, OUT nb_err)` | Insertion transactionnelle d'un lot via `tmp_lot` |
| `rafraichir_dashboard()` | Recalcul des agrégats quotidiens |
| `purger_logs(jours_retention)` | Maintenance et rotation des logs |

---

## Triggers

| Trigger | Événement | Rôle |
|---|---|---|
| `trg_annonce_before_ins` | BEFORE INSERT | Normalisation titre, statut, niveau |
| `trg_annonce_after_ins` | AFTER INSERT | Notification auto si score ≥ 100 |
| `trg_annonce_after_upd` | AFTER UPDATE | Log des changements de statut |
| `trg_annonce_mot_cle_after_ins` | AFTER INSERT | Recalcul dynamique du score |

---

## Dashboard — KPI disponibles

- Nombre total de marchés détectés
- Taux de pertinence (score ≥ 50)
- Répartition par niveau de priorité
- Évolution temporelle sur 30 jours
- Répartition géographique par département
- Top sources par volume et qualité
- Annonces prioritaires avec délai critique (< 14 jours)

---

## Installation

### Prérequis
- MySQL 8.0+
- Activer le scheduler d'événements : `SET GLOBAL event_scheduler = ON;`

### Exécution complète

```bash
mysql -u root -p < sql/00_MASTER.sql
```

### Exécution fichier par fichier

```bash
mysql -u root -p < sql/01_DDL_schema.sql
mysql -u root -p veille_unitee < sql/02_DDL_fonctions.sql
mysql -u root -p veille_unitee < sql/03_DDL_procedures.sql
mysql -u root -p veille_unitee < sql/04_DDL_triggers.sql
mysql -u root -p veille_unitee < sql/06_DML_donnees_test.sql
mysql -u root -p veille_unitee < sql/07_dashboard_vues.sql
```

---

## Sauvegarde

Stratégie complète documentée dans `08_sauvegarde.sql` :
- Dump quotidien à 02h00 via cron (`mysqldump --routines --triggers --events`)
- Rétention 7 jours glissants
- Log des sauvegardes dans `log_technique`
- Procédure de vérification post-restauration

---

## Ressources

- [dbdiagram.io](https://dbdiagram.io/d) — Visualisation du MPD
- [BOAMP](https://www.boamp.fr) — Bulletin officiel des annonces des marchés publics
- [TED](https://ted.europa.eu) — Tenders Electronic Daily (Europe)
- [unitee](https://www.unit-ee.com) — Contexte métier de l'étude de cas
