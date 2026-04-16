#!/usr/bin/env bash
# Repackage un répertoire WAR extrait en un nouveau fichier WAR.
# Usage : ./02_repackage_war.sh <dossier_exploded> <nouveau.war>
#
# Seuls les fichiers UI modifiés sont re-zippés avec les JARs/classes
# d'origine — aucune recompilation Maven nécessaire.

set -euo pipefail

EXPLODED_DIR="${1:-}"
OUTPUT_WAR="${2:-}"

if [[ -z "$EXPLODED_DIR" || -z "$OUTPUT_WAR" ]]; then
    echo "Usage: $0 <dossier_exploded> <nouveau.war>"
    echo ""
    echo "Exemple :"
    echo "  $0 ./cmdbuild-exploded ./cmdbuild-modified.war"
    exit 1
fi

if [[ ! -d "$EXPLODED_DIR" ]]; then
    echo "ERREUR : Le répertoire '$EXPLODED_DIR' n'existe pas."
    exit 1
fi

OUTPUT_ABS=$(realpath -m "$OUTPUT_WAR")
EXPLODED_ABS=$(realpath "$EXPLODED_DIR")

echo "=== Repackaging WAR CMDBuild ==="
echo "Source  : $EXPLODED_ABS"
echo "Sortie  : $OUTPUT_ABS"
echo ""

# Supprimer le WAR de sortie s'il existe déjà
[[ -f "$OUTPUT_ABS" ]] && rm -f "$OUTPUT_ABS"

# Repackager depuis le répertoire exploded
# jar/zip doit être lancé depuis le répertoire lui-même pour avoir
# les chemins relatifs corrects dans l'archive.
(
    cd "$EXPLODED_ABS"
    zip -q -r "$OUTPUT_ABS" .
)

SIZE=$(du -sh "$OUTPUT_ABS" | cut -f1)
echo "[OK] WAR généré : $OUTPUT_ABS ($SIZE)"
echo ""
echo "=== Vérification du contenu ==="
unzip -l "$OUTPUT_ABS" | tail -5

echo ""
echo "Déployez ce WAR dans Tomcat (webapps/) ou utilisez le mode"
echo "exploded avec le script 03_deploy_exploded.sh pour recharger"
echo "à chaud sans redémarrer Tomcat."
