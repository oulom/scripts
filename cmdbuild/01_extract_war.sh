#!/usr/bin/env bash
# Extrait un WAR CMDBuild dans un répertoire de travail pour modification de l'IHM.
# Usage : ./01_extract_war.sh <fichier.war> [dossier_cible]
#
# Le WAR est une archive ZIP standard. On extrait tout, puis on identifie
# les artefacts UI (HTML/JS/CSS/resources) séparément des JARs/classes Java
# afin de ne recompiler que ce qui est nécessaire.

set -euo pipefail

WAR_FILE="${1:-}"
TARGET_DIR="${2:-./cmdbuild-exploded}"

if [[ -z "$WAR_FILE" ]]; then
    echo "Usage: $0 <fichier.war> [dossier_cible]"
    echo ""
    echo "Exemple :"
    echo "  $0 cmdbuild-3.4.war ./cmdbuild-exploded"
    exit 1
fi

if [[ ! -f "$WAR_FILE" ]]; then
    echo "ERREUR : Le fichier WAR '$WAR_FILE' n'existe pas."
    exit 1
fi

WAR_ABS=$(realpath "$WAR_FILE")
WAR_NAME=$(basename "$WAR_FILE" .war)

echo "=== Extraction du WAR CMDBuild ==="
echo "Source  : $WAR_ABS"
echo "Cible   : $TARGET_DIR"
echo ""

# Créer le répertoire cible
mkdir -p "$TARGET_DIR"

# Extraire le WAR (= ZIP)
unzip -q -o "$WAR_ABS" -d "$TARGET_DIR"

echo "[OK] WAR extrait dans : $TARGET_DIR"
echo ""

# Inventaire des ressources UI (tout ce qui n'est pas Java)
UI_MANIFEST="$TARGET_DIR/../ui-files.txt"
echo "=== Inventaire des fichiers UI ==="
find "$TARGET_DIR" \
    -not -path "*/WEB-INF/lib/*" \
    -not -path "*/WEB-INF/classes/*" \
    -not -name "*.jar" \
    -not -name "*.class" \
    -type f \
    | sort > "$UI_MANIFEST"

UI_COUNT=$(wc -l < "$UI_MANIFEST")
echo "[OK] $UI_COUNT fichiers UI répertoriés dans : $UI_MANIFEST"
echo ""

# Résumé de la structure
echo "=== Structure du répertoire extrait ==="
if command -v tree &>/dev/null; then
    tree -L 3 --dirsfirst "$TARGET_DIR" 2>/dev/null | head -60
else
    find "$TARGET_DIR" -maxdepth 3 -type d | sort | sed "s|$TARGET_DIR||" | sed 's|^/||'
fi

echo ""
echo "Prochaine étape : modifiez les fichiers UI dans '$TARGET_DIR'"
echo "Puis lancez     : ./02_repackage_war.sh $TARGET_DIR $WAR_NAME-modified.war"
