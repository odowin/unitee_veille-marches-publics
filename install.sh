#!/bin/bash
# install.sh — Lance le projet veille_unitee depuis zéro

set -e

echo "Suppression de la base existante..."
sudo mysql -e "DROP DATABASE IF EXISTS veille_unitee;"

echo "Creation du schema..."
sudo mysql < sql/01_DDL_schema.sql

echo "Chargement des fonctions..."
sudo mysql veille_unitee < sql/02_DDL_fonctions.sql

echo "Chargement des procedures..."
sudo mysql veille_unitee < sql/03_DDL_procedures.sql

echo "Chargement des triggers..."
sudo mysql veille_unitee < sql/04_DDL_triggers.sql

echo "Insertion des donnees de test..."
sudo mysql veille_unitee < sql/06_DML_donnees_test.sql

echo "Creation des vues dashboard..."
sudo mysql veille_unitee < sql/07_dashboard_vues.sql

echo ""
echo "Base prete. Verification :"
sudo mysql veille_unitee -e "SELECT titre, score, niveau FROM annonce;"
