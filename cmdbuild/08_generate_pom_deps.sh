#!/usr/bin/env bash
# Inspecte les JARs dans WEB-INF/lib/ d'un WAR et génère :
#   - Un snippet <dependencies> prêt à coller dans un pom.xml
#   - Un rapport lisible des JARs détectés avec leurs coordonnées Maven
#
# Ce script est non-destructif : il ne modifie ni le WAR ni ~/.m2.
# Il est utile pour auditer le contenu avant d'utiliser le script 06 ou 07.
#
# Usage :
#   ./08_generate_pom_deps.sh <fichier.war> [groupId] [version]
#
# Exemples :
#   ./08_generate_pom_deps.sh cmdbuild.war
#   ./08_generate_pom_deps.sh cmdbuild-3.4.war org.cmdbuild 3.4

set -euo pipefail

WAR_FILE="${1:-}"
GROUP_ID="${2:-org.cmdbuild.local}"
VERSION="${3:-WAR-SNAPSHOT}"

if [[ -z "$WAR_FILE" ]]; then
    echo "Usage: $0 <fichier.war> [groupId] [version]"
    echo ""
    echo "Exemple : $0 cmdbuild-3.4.war org.cmdbuild 3.4"
    exit 1
fi

if [[ ! -f "$WAR_FILE" ]]; then
    echo "ERREUR : WAR introuvable : $WAR_FILE"
    exit 1
fi

WAR_ABS=$(realpath "$WAR_FILE")
TMPDIR_JARS=$(mktemp -d)
trap 'rm -rf "$TMPDIR_JARS"' EXIT

echo "=== Analyse des JARs du WAR ==="
echo "WAR     : $WAR_ABS"
echo "GroupId : $GROUP_ID (pour les JARs CMDBuild)"
echo "Version : $VERSION"
echo ""

# Extraire uniquement WEB-INF/lib/
unzip -q "$WAR_ABS" "WEB-INF/lib/*.jar" -d "$TMPDIR_JARS" 2>/dev/null || \
unzip -q "$WAR_ABS" -d "$TMPDIR_JARS"

LIB_DIR="$TMPDIR_JARS/WEB-INF/lib"
if [[ ! -d "$LIB_DIR" ]]; then
    echo "ERREUR : WEB-INF/lib/ non trouvé dans le WAR."
    exit 1
fi

JAR_LIST=("$LIB_DIR"/*.jar)
JAR_COUNT=${#JAR_LIST[@]}

echo "JARs trouvés : $JAR_COUNT"
echo ""

# ── Colonnes : TYPE | groupId | artifactId | version ──────────────────────────
printf "%-10s %-45s %-40s %s\n" "TYPE" "groupId" "artifactId" "version"
printf '%s\n' "$(printf '─%.0s' {1..110})"

CMDBUILD_JARS=()
THIRDPARTY_JARS=()

for JAR in "${JAR_LIST[@]}"; do
    BASENAME=$(basename "$JAR" .jar)

    if [[ "$BASENAME" =~ ^(.*)-([0-9][^-]*.*)$ ]]; then
        A="${BASH_REMATCH[1]}"
        V="${BASH_REMATCH[2]}"
        if [[ "$A" == cmdbuild* ]]; then
            G="$GROUP_ID"; TYPE="cmdbuild"
        else
            G="$GROUP_ID.thirdparty"; TYPE="tierce"
        fi
    else
        A="$BASENAME"; V="$VERSION"
        G="$GROUP_ID"; TYPE="cmdbuild"
    fi

    printf "%-10s %-45s %-40s %s\n" "$TYPE" "$G" "$A" "$V"

    if [[ "$TYPE" == "cmdbuild" ]]; then
        CMDBUILD_JARS+=("$G:$A:$V")
    else
        THIRDPARTY_JARS+=("$G:$A:$V")
    fi
done

echo ""
echo "Résumé : ${#CMDBUILD_JARS[@]} JARs CMDBuild, ${#THIRDPARTY_JARS[@]} JARs tiers"
echo ""

# ── Génération du snippet pom.xml ─────────────────────────────────────────────
OUT_FILE="$(dirname "$WAR_ABS")/pom-dependencies-snippet.xml"

{
cat <<'HEADER'
<!--
  Dépendances extraites automatiquement du WAR CMDBuild.
  Généré par : 08_generate_pom_deps.sh

  Prérequis : avoir d'abord installé les JARs avec l'une de ces commandes :
    Option A (dans ~/.m2)    : ./06_install_jars_to_m2.sh <fichier.war>
    Option B (dépôt fichier) : ./07_local_repo.sh <fichier.war> ./war-repo

  Pour l'option B, ajoutez aussi dans votre pom.xml :
    <repositories>
      <repository>
        <id>war-local</id>
        <url>file://${project.basedir}/war-repo</url>
      </repository>
    </repositories>
-->
HEADER

echo ""
echo "<!-- ══ JARs CMDBuild ══════════════════════════════════════════════════ -->"
echo "<dependencies>"
for ENTRY in "${CMDBUILD_JARS[@]}"; do
    IFS=':' read -r G A V <<< "$ENTRY"
    echo "    <dependency>"
    echo "        <groupId>$G</groupId>"
    echo "        <artifactId>$A</artifactId>"
    echo "        <version>$V</version>"
    echo "    </dependency>"
done

echo ""
echo "    <!-- ══ JARs tiers ═══════════════════════════════════════════════════ -->"
for ENTRY in "${THIRDPARTY_JARS[@]}"; do
    IFS=':' read -r G A V <<< "$ENTRY"
    echo "    <dependency>"
    echo "        <groupId>$G</groupId>"
    echo "        <artifactId>$A</artifactId>"
    echo "        <version>$V</version>"
    echo "    </dependency>"
done
echo "</dependencies>"
} > "$OUT_FILE"

echo "=== Snippet pom.xml généré ==="
echo "Fichier : $OUT_FILE"
echo ""
echo "Aperçu (10 premières dépendances) :"
grep -A3 "<dependency>" "$OUT_FILE" | head -40
echo "..."
echo ""
echo "Prochaines étapes :"
echo "  1. Installer les JARs dans ~/.m2  : ./06_install_jars_to_m2.sh $WAR_FILE $GROUP_ID $VERSION"
echo "  2. Ou créer un dépôt fichier Git  : ./07_local_repo.sh $WAR_FILE ./war-repo $GROUP_ID $VERSION"
echo "  3. Copier $OUT_FILE dans votre pom.xml"
