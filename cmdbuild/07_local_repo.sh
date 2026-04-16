#!/usr/bin/env bash
# Crée un dépôt Maven au format "file repository" à partir des JARs du WAR.
#
# Alternative au script 06 quand Maven n'est pas installé, ou pour partager
# un dépôt local avec l'équipe (en le commitant dans le dépôt Git du projet).
#
# Un "file repository" Maven suit la structure :
#   <groupId.path>/<artifactId>/<version>/<artifactId>-<version>.jar
#   <groupId.path>/<artifactId>/<version>/<artifactId>-<version>.pom
#
# Dans le pom.xml, il suffit d'ajouter :
#   <repositories>
#     <repository>
#       <id>war-local</id>
#       <url>file://${project.basedir}/war-repo</url>
#     </repository>
#   </repositories>
#
# Usage :
#   ./07_local_repo.sh <fichier.war> [dossier_repo] [groupId] [version]
#
# Exemples :
#   ./07_local_repo.sh cmdbuild.war ./war-repo
#   ./07_local_repo.sh cmdbuild-3.4.war ./war-repo org.cmdbuild 3.4

set -euo pipefail

WAR_FILE="${1:-}"
REPO_DIR="${2:-./war-repo}"
GROUP_ID="${3:-org.cmdbuild.local}"
VERSION="${4:-WAR-SNAPSHOT}"

if [[ -z "$WAR_FILE" ]]; then
    echo "Usage: $0 <fichier.war> [dossier_repo] [groupId] [version]"
    echo ""
    echo "Exemples :"
    echo "  $0 cmdbuild-3.4.war ./war-repo"
    echo "  $0 cmdbuild-3.4.war ./war-repo org.cmdbuild 3.4"
    exit 1
fi

if [[ ! -f "$WAR_FILE" ]]; then
    echo "ERREUR : WAR introuvable : $WAR_FILE"
    exit 1
fi

WAR_ABS=$(realpath "$WAR_FILE")
REPO_ABS=$(realpath -m "$REPO_DIR")
TMPDIR_JARS=$(mktemp -d)
trap 'rm -rf "$TMPDIR_JARS"' EXIT

echo "=== Création du dépôt Maven local (file repository) ==="
echo "WAR     : $WAR_ABS"
echo "Dépôt   : $REPO_ABS"
echo "GroupId : $GROUP_ID"
echo "Version : $VERSION"
echo ""

# Extraire WEB-INF/lib/
echo "[1/4] Extraction de WEB-INF/lib/ ..."
unzip -q "$WAR_ABS" "WEB-INF/lib/*.jar" -d "$TMPDIR_JARS" 2>/dev/null || \
unzip -q "$WAR_ABS" -d "$TMPDIR_JARS"

LIB_DIR="$TMPDIR_JARS/WEB-INF/lib"
if [[ ! -d "$LIB_DIR" ]]; then
    echo "ERREUR : WEB-INF/lib/ non trouvé dans le WAR."
    exit 1
fi

JAR_LIST=("$LIB_DIR"/*.jar)
JAR_COUNT=${#JAR_LIST[@]}
echo "[OK] $JAR_COUNT JARs trouvés"
echo ""

mkdir -p "$REPO_ABS"

# Fichiers de sortie pom.xml
DEP_FILE="$REPO_ABS/dependencies-snippet.xml"
REPO_SNIPPET="$REPO_ABS/repository-snippet.xml"

echo "[2/4] Population du dépôt ..."
echo ""

OK=0

generate_pom() {
    local g="$1" a="$2" v="$3"
    cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<project>
  <modelVersion>4.0.0</modelVersion>
  <groupId>$g</groupId>
  <artifactId>$a</artifactId>
  <version>$v</version>
  <packaging>jar</packaging>
</project>
EOF
}

declare -a ARTIFACTS=()

for JAR in "${JAR_LIST[@]}"; do
    BASENAME=$(basename "$JAR" .jar)

    if [[ "$BASENAME" =~ ^(.*)-([0-9][^-]*.*)$ ]]; then
        ARTIFACT_ID="${BASH_REMATCH[1]}"
        JAR_VERSION="${BASH_REMATCH[2]}"
        if [[ "$ARTIFACT_ID" == cmdbuild* ]]; then
            G="$GROUP_ID"; V="$VERSION"
        else
            G="$GROUP_ID.thirdparty"; V="$JAR_VERSION"
        fi
    else
        ARTIFACT_ID="$BASENAME"
        G="$GROUP_ID"; V="$VERSION"
    fi

    # Construire le chemin dans le dépôt : groupId/artifactId/version/
    G_PATH="${G//.//}"
    DEST_DIR="$REPO_ABS/$G_PATH/$ARTIFACT_ID/$V"
    mkdir -p "$DEST_DIR"

    # Copier le JAR
    cp "$JAR" "$DEST_DIR/${ARTIFACT_ID}-${V}.jar"

    # Générer le POM minimal
    generate_pom "$G" "$ARTIFACT_ID" "$V" > "$DEST_DIR/${ARTIFACT_ID}-${V}.pom"

    printf "  %-55s → %s\n" "$BASENAME.jar" "$G_PATH/$ARTIFACT_ID/$V/"
    ARTIFACTS+=("$G:$ARTIFACT_ID:$V")
    ((OK++))
done

# Générer le snippet <dependencies>
echo "[3/4] Génération des snippets pom.xml ..."

{
    echo "<!-- Collez ce bloc dans la section <dependencies> de votre pom.xml -->"
    echo "<dependencies>"
    for ENTRY in "${ARTIFACTS[@]}"; do
        IFS=':' read -r G A V <<< "$ENTRY"
        echo "    <dependency>"
        echo "        <groupId>$G</groupId>"
        echo "        <artifactId>$A</artifactId>"
        echo "        <version>$V</version>"
        echo "    </dependency>"
    done
    echo "</dependencies>"
} > "$DEP_FILE"

# Générer le snippet <repositories>
REPO_URL="file://\${project.basedir}/$(basename "$REPO_ABS")"
{
    echo "<!-- Collez ce bloc dans votre pom.xml (avant <dependencies>) -->"
    echo "<repositories>"
    echo "    <repository>"
    echo "        <id>war-local</id>"
    echo "        <name>Dépôt local extrait du WAR CMDBuild</name>"
    echo "        <url>$REPO_URL</url>"
    echo "    </repository>"
    echo "</repositories>"
} > "$REPO_SNIPPET"

echo ""
echo "[4/4] Résumé :"
echo "  JARs traités : $OK"
echo "  Dépôt créé  : $REPO_ABS/"
echo ""
echo "=== Intégration dans votre pom.xml ==="
echo ""
echo "--- Étape 1 : déclarer le dépôt local ---"
cat "$REPO_SNIPPET"
echo ""
echo "--- Étape 2 : ajouter les dépendances ---"
echo "(voir $DEP_FILE pour la liste complète)"
echo ""
head -15 "$DEP_FILE"
echo "    ..."
echo "</dependencies>"
echo ""
echo "=== Pour partager avec l'équipe ==="
echo "Committez le dossier '$(basename "$REPO_ABS")/' dans Git :"
echo "  git add $(basename "$REPO_ABS")/"
echo "  git commit -m 'chore: dépôt Maven local extrait du WAR CMDBuild'"
