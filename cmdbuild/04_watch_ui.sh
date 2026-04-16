#!/usr/bin/env bash
# Surveille les modifications de fichiers UI dans le répertoire source
# et les synchronise automatiquement vers le répertoire exploded (ou Tomcat).
#
# Usage : ./04_watch_ui.sh <dossier_source_ui> <dossier_cible>
#
# Prérequis : inotify-tools (Linux) ou fswatch (macOS)
#   Linux : sudo apt-get install inotify-tools
#   macOS : brew install fswatch
#
# Exemples :
#   ./04_watch_ui.sh ./src/ui ./cmdbuild-exploded
#   ./04_watch_ui.sh ./cmdbuild-exploded /opt/tomcat/webapps/cmdbuild

set -euo pipefail

SOURCE_DIR="${1:-}"
TARGET_DIR="${2:-}"

if [[ -z "$SOURCE_DIR" || -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <dossier_source_ui> <dossier_cible>"
    echo ""
    echo "Exemples :"
    echo "  $0 ./src/ui ./cmdbuild-exploded"
    echo "  $0 ./cmdbuild-exploded /opt/tomcat/webapps/cmdbuild"
    exit 1
fi

if [[ ! -d "$SOURCE_DIR" ]]; then
    echo "ERREUR : Le répertoire source '$SOURCE_DIR' n'existe pas."
    exit 1
fi

if [[ ! -d "$TARGET_DIR" ]]; then
    echo "ERREUR : Le répertoire cible '$TARGET_DIR' n'existe pas."
    exit 1
fi

SOURCE_ABS=$(realpath "$SOURCE_DIR")
TARGET_ABS=$(realpath "$TARGET_DIR")

# Extensions UI à surveiller
UI_EXTENSIONS="html|js|css|less|scss|json|xml|png|jpg|gif|svg|ico|woff|woff2|ttf|eot"

echo "=== Surveillance des modifications UI ==="
echo "Source  : $SOURCE_ABS"
echo "Cible   : $TARGET_ABS"
echo "Types   : $UI_EXTENSIONS"
echo ""
echo "Appuyez sur Ctrl+C pour arrêter."
echo ""

sync_file() {
    local file="$1"
    local rel_path="${file#$SOURCE_ABS/}"
    local dest="$TARGET_ABS/$rel_path"
    mkdir -p "$(dirname "$dest")"
    cp -f "$file" "$dest"
    echo "[$(date '+%H:%M:%S')] Synchronisé : $rel_path"
}

# Détecter l'outil de surveillance disponible
if command -v inotifywait &>/dev/null; then
    # Linux : inotify-tools
    echo "[INFO] Utilisation de inotifywait (Linux)"
    inotifywait -m -r -e close_write,moved_to,create "$SOURCE_ABS" \
        --format '%w%f' \
        | while IFS= read -r changed_file; do
            # Filtrer par extension
            ext="${changed_file##*.}"
            if echo "$ext" | grep -qiE "^($UI_EXTENSIONS)$"; then
                sync_file "$changed_file"
            fi
        done

elif command -v fswatch &>/dev/null; then
    # macOS ou Linux avec fswatch
    echo "[INFO] Utilisation de fswatch"
    fswatch -r "$SOURCE_ABS" | while IFS= read -r changed_file; do
        if [[ -f "$changed_file" ]]; then
            ext="${changed_file##*.}"
            if echo "$ext" | grep -qiE "^($UI_EXTENSIONS)$"; then
                sync_file "$changed_file"
            fi
        fi
    done

else
    # Fallback : polling toutes les 2 secondes
    echo "[WARN] inotifywait et fswatch non trouvés — mode polling (2s)"
    echo "       Installez inotify-tools pour une surveillance temps réel :"
    echo "       sudo apt-get install inotify-tools"
    echo ""

    declare -A file_mtimes

    # Initialiser les mtimes
    while IFS= read -r -d '' f; do
        file_mtimes["$f"]=$(stat -c '%Y' "$f" 2>/dev/null || echo 0)
    done < <(find "$SOURCE_ABS" -type f -print0)

    while true; do
        while IFS= read -r -d '' f; do
            mtime=$(stat -c '%Y' "$f" 2>/dev/null || echo 0)
            prev="${file_mtimes[$f]:-0}"
            if [[ "$mtime" != "$prev" ]]; then
                file_mtimes["$f"]="$mtime"
                ext="${f##*.}"
                if echo "$ext" | grep -qiE "^($UI_EXTENSIONS)$"; then
                    sync_file "$f"
                fi
            fi
        done < <(find "$SOURCE_ABS" -type f -print0)
        sleep 2
    done
fi
