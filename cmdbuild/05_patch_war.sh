#!/usr/bin/env bash
# Applique un patch de fichiers UI directement dans un WAR existant,
# sans extraire l'intégralité de l'archive.
#
# Usage : ./05_patch_war.sh <fichier.war> <fichier_ui_local> <chemin_dans_war>
#
# Exemple — remplacer la feuille de style principale :
#   ./05_patch_war.sh cmdbuild.war ./mon-theme.css css/cmdbuild.css
#
# Exemple — remplacer un fichier JavaScript :
#   ./05_patch_war.sh cmdbuild.war ./custom.js javascript/cmdbuild/view/main.js
#
# Cette approche modifie uniquement l'entrée ciblée dans l'archive ZIP —
# les JARs et classes Java ne sont pas touchés.

set -euo pipefail

WAR_FILE="${1:-}"
LOCAL_FILE="${2:-}"
WAR_PATH="${3:-}"

if [[ -z "$WAR_FILE" || -z "$LOCAL_FILE" || -z "$WAR_PATH" ]]; then
    echo "Usage: $0 <fichier.war> <fichier_ui_local> <chemin_dans_war>"
    echo ""
    echo "Exemples :"
    echo "  $0 cmdbuild.war ./mon-logo.png images/logo.png"
    echo "  $0 cmdbuild.war ./custom.css css/custom.css"
    echo "  $0 cmdbuild.war ./index.jsp index.jsp"
    exit 1
fi

if [[ ! -f "$WAR_FILE" ]]; then
    echo "ERREUR : WAR introuvable : $WAR_FILE"
    exit 1
fi

if [[ ! -f "$LOCAL_FILE" ]]; then
    echo "ERREUR : Fichier local introuvable : $LOCAL_FILE"
    exit 1
fi

WAR_ABS=$(realpath "$WAR_FILE")
LOCAL_ABS=$(realpath "$LOCAL_FILE")

echo "=== Patch du WAR ==="
echo "WAR       : $WAR_ABS"
echo "Fichier   : $LOCAL_ABS"
echo "Cible ZIP : $WAR_PATH"
echo ""

# Vérifier que le chemin existe dans le WAR
if ! unzip -l "$WAR_ABS" "$WAR_PATH" &>/dev/null; then
    echo "[WARN] Le chemin '$WAR_PATH' n'existe pas encore dans le WAR."
    echo "       Il sera ajouté comme nouvelle entrée."
fi

# zip -j : pas de récursion, juste le fichier
# On place le fichier local avec le bon nom relatif dans le WAR
TMPDIR_PATCH=$(mktemp -d)
trap 'rm -rf "$TMPDIR_PATCH"' EXIT

# Reproduire l'arborescence pour que zip conserve le chemin relatif
WAR_DIR=$(dirname "$WAR_PATH")
mkdir -p "$TMPDIR_PATCH/$WAR_DIR"
cp "$LOCAL_ABS" "$TMPDIR_PATCH/$WAR_PATH"

(
    cd "$TMPDIR_PATCH"
    zip -q "$WAR_ABS" "$WAR_PATH"
)

echo "[OK] Patch appliqué : $WAR_PATH"
echo ""
echo "Vérification :"
unzip -l "$WAR_ABS" "$WAR_PATH"
echo ""
echo "Redéployez le WAR dans Tomcat pour prendre en compte le changement."
