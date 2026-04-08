#!/usr/bin/env python3
"""
export_data.py
Exporte les données MySQL de veille_unitee vers des fichiers JSON statiques
dans docs/data/ pour alimenter le dashboard GitHub Pages.

Usage :
    python docs/export_data.py
"""

import json
import subprocess
from datetime import date, datetime
from pathlib import Path

OUTPUT_DIR = Path(__file__).parent / "data"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)


def mysql_query(sql):
    """Exécute une requête MySQL et retourne les résultats en liste de dicts."""
    cmd = ["sudo", "mysql", "veille_unitee", "--batch", "--skip-column-names", "-e", sql]
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        print(f"Erreur MySQL : {result.stderr}")
        return []
    rows = []
    lines = result.stdout.strip().split("\n")
    for line in lines:
        if line:
            rows.append(line.split("\t"))
    return rows


def save(filename, data):
    path = OUTPUT_DIR / filename
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2, default=str)
    print(f"  {filename} ({len(data) if isinstance(data, list) else 1} entrée(s))")


# ── KPI global ────────────────────────────────────────────────────────────────
rows = mysql_query("""
    SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN DATE(cree_le) = CURDATE() THEN 1 ELSE 0 END) AS aujourd_hui,
        SUM(CASE WHEN date_limite < NOW()        THEN 1 ELSE 0 END) AS expirees,
        SUM(CASE WHEN statut = 'RESPONDED'       THEN 1 ELSE 0 END) AS repondues,
        SUM(CASE WHEN score >= 50                THEN 1 ELSE 0 END) AS pertinentes,
        ROUND(AVG(score), 1)                                         AS score_moyen
    FROM annonce;
""")
if rows:
    r = rows[0]
    save("kpi_global.json", {
        "total":        int(r[0]),
        "aujourd_hui":  int(r[1]),
        "expirees":     int(r[2]),
        "repondues":    int(r[3]),
        "pertinentes":  int(r[4]),
        "score_moyen":  float(r[5]) if r[5] != "NULL" else 0,
        "generated_at": datetime.now().isoformat()
    })

# ── Répartition par niveau (camembert) ───────────────────────────────────────
rows = mysql_query("""
    SELECT niveau, COUNT(*) AS nb
    FROM annonce
    GROUP BY niveau
    ORDER BY nb DESC;
""")
save("repartition_niveau.json", [
    {"niveau": r[0], "nb": int(r[1])} for r in rows
])

# ── Répartition par statut ────────────────────────────────────────────────────
rows = mysql_query("""
    SELECT statut, COUNT(*) AS nb
    FROM annonce
    GROUP BY statut
    ORDER BY nb DESC;
""")
save("repartition_statut.json", [
    {"statut": r[0], "nb": int(r[1])} for r in rows
])

# ── Evolution temporelle (30 derniers jours) ──────────────────────────────────
rows = mysql_query("""
    SELECT DATE(cree_le) AS jour, COUNT(*) AS nb, ROUND(AVG(score),1) AS score_moy
    FROM annonce
    WHERE cree_le >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
    GROUP BY DATE(cree_le)
    ORDER BY jour;
""")
save("evolution_temporelle.json", [
    {"jour": r[0], "nb": int(r[1]), "score_moyen": float(r[2])} for r in rows
])

# ── Top sources ───────────────────────────────────────────────────────────────
rows = mysql_query("""
    SELECT s.nom, COUNT(a.id_annonce) AS nb, ROUND(AVG(a.score),1) AS score_moy
    FROM source s
    LEFT JOIN annonce a ON s.id_source = a.id_source
    GROUP BY s.id_source, s.nom
    ORDER BY nb DESC;
""")
save("top_sources.json", [
    {"source": r[0], "nb": int(r[1]), "score_moyen": float(r[2]) if r[2] != "NULL" else 0}
    for r in rows
])

# ── Répartition géographique ──────────────────────────────────────────────────
rows = mysql_query("""
    SELECT IFNULL(localisation, 'Non renseigné') AS zone,
           COUNT(*) AS nb,
           ROUND(AVG(score),1) AS score_moy
    FROM annonce
    GROUP BY localisation
    ORDER BY nb DESC
    LIMIT 10;
""")
save("repartition_geo.json", [
    {"zone": r[0], "nb": int(r[1]), "score_moyen": float(r[2]) if r[2] != "NULL" else 0}
    for r in rows
])

# ── Liste des annonces ────────────────────────────────────────────────────────
rows = mysql_query("""
    SELECT a.titre, s.nom AS source, a.budget, a.score, a.niveau,
           a.statut, a.date_limite, a.localisation
    FROM annonce a
    LEFT JOIN source s ON a.id_source = s.id_source
    ORDER BY a.score DESC;
""")
save("annonces.json", [
    {
        "titre":        r[0],
        "source":       r[1],
        "budget":       float(r[2]) if r[2] != "NULL" else None,
        "score":        float(r[3]),
        "niveau":       r[4],
        "statut":       r[5],
        "date_limite":  r[6],
        "localisation": r[7]
    }
    for r in rows
])

# ── Logs récents ──────────────────────────────────────────────────────────────
rows = mysql_query("""
    SELECT action, detail, statut, cree_le
    FROM log_technique
    ORDER BY cree_le DESC
    LIMIT 20;
""")
save("logs_recents.json", [
    {"action": r[0], "detail": r[1], "statut": r[2], "date": r[3]}
    for r in rows
])

print("\nExport termine. Fichiers dans docs/data/")
print("Commit + push pour mettre a jour GitHub Pages.")
