#!/usr/bin/env bash
# Installe les JARs présents dans WEB-INF/lib/ d'un WAR directement dans
# le dépôt Maven local (~/.m2/repository) sous un groupId commun.
#
# Après ce script, tous les JARs sont utilisables comme dépendances Maven
# normales dans votre pom.xml — sans recompiler les sources ni télécharger.
#
# Usage :
#   ./06_install_jars_to_m2.sh <fichier.war> [groupId] [version]
#
# Exemples :
#   ./06_install_jars_to_m2.sh cmdbuild.war
#   ./06_install_jars_to_m2.sh cmdbuild-3.4.war org.cmdbuild 3.4
#   ./06_install_jars_to_m2.sh cmdbuild.war com.mycompany.cmdbuild 1.0-LOCAL
#
# Les JARs dont le nom contient déjà une version (ex: commons-lang3-3.12.0.jar)
# sont déposés avec leur groupId/version d'origine quand ils sont reconnus.
# Les JARs propres à CMDBuild (préfixe "cmdbuild-") sont installés sous
# le groupId fourni.

set -euo pipefail

WAR_FILE="${1:-}"
GROUP_ID="${2:-org.cmdbuild.local}"
VERSION="${3:-WAR-SNAPSHOT}"

if [[ -z "$WAR_FILE" ]]; then
    echo "Usage: $0 <fichier.war> [groupId] [version]"
    echo ""
    echo "Exemples :"
    echo "  $0 cmdbuild-3.4.war"
    echo "  $0 cmdbuild-3.4.war org.cmdbuild 3.4"
    exit 1
fi

if [[ ! -f "$WAR_FILE" ]]; then
    echo "ERREUR : WAR introuvable : $WAR_FILE"
    exit 1
fi

if ! command -v mvn &>/dev/null; then
    echo "ERREUR : 'mvn' n'est pas dans le PATH."
    echo "Installez Maven : sudo apt-get install maven"
    echo ""
    echo "Alternative sans Maven : utilisez le script 07_local_repo.sh"
    exit 1
fi

WAR_ABS=$(realpath "$WAR_FILE")
TMPDIR_JARS=$(mktemp -d)
trap 'rm -rf "$TMPDIR_JARS"' EXIT

echo "=== Installation des JARs du WAR dans ~/.m2 ==="
echo "WAR     : $WAR_ABS"
echo "GroupId : $GROUP_ID"
echo "Version : $VERSION"
echo ""

# Extraire uniquement WEB-INF/lib/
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
echo "[OK] $JAR_COUNT JARs trouvés dans WEB-INF/lib/"
echo ""

# Fichier de log des dépendances générées
DEP_FILE="$(dirname "$WAR_ABS")/war-dependencies.xml"
echo "<!-- Dépendances extraites de $WAR_FILE le $(date '+%Y-%m-%d') -->" > "$DEP_FILE"
echo "<dependencies>" >> "$DEP_FILE"

OK=0
SKIP=0
FAIL=0

echo "[2/4] Installation dans ~/.m2 ..."
echo ""

for JAR in "${JAR_LIST[@]}"; do
    BASENAME=$(basename "$JAR" .jar)

    # Tenter de déduire groupId:artifactId:version depuis le nom du JAR
    # Forme courante : artifactId-version.jar  (ex: commons-lang3-3.12.0.jar)
    # On sépare sur le dernier segment qui ressemble à une version (chiffre en tête)
    if [[ "$BASENAME" =~ ^(.*)-([0-9][^-]*.*)$ ]]; then
        ARTIFACT_ID="${BASH_REMATCH[1]}"
        JAR_VERSION="${BASH_REMATCH[2]}"
        # Pour les JARs CMDBuild propres, on impose le groupId fourni
        if [[ "$ARTIFACT_ID" == cmdbuild* ]]; then
            G="$GROUP_ID"
            V="$VERSION"
        else
            # Pour les bibliothèques tierces déjà dans Maven Central,
            # on installe quand même pour garantir la disponibilité offline.
            G="$GROUP_ID.thirdparty"
            V="$JAR_VERSION"
        fi
    else
        ARTIFACT_ID="$BASENAME"
        JAR_VERSION="$VERSION"
        G="$GROUP_ID"
        V="$VERSION"
    fi

    printf "  %-55s → %s:%s:%s\n" "$BASENAME.jar" "$G" "$ARTIFACT_ID" "$V"

    if mvn install:install-file \
            -Dfile="$JAR" \
            -DgroupId="$G" \
            -DartifactId="$ARTIFACT_ID" \
            -Dversion="$V" \
            -Dpackaging=jar \
            -DgeneratePom=true \
            -q 2>/dev/null; then
        ((OK++))
        cat >> "$DEP_FILE" <<EOF
    <dependency>
        <groupId>$G</groupId>
        <artifactId>$ARTIFACT_ID</artifactId>
        <version>$V</version>
    </dependency>
EOF
    else
        echo "    [WARN] Échec pour $BASENAME"
        ((FAIL++))
    fi
done

echo "</dependencies>" >> "$DEP_FILE"

echo ""
echo "[3/4] Résumé :"
echo "  Installés avec succès : $OK"
echo "  Échecs                : $FAIL"
echo ""
echo "[4/4] Fichier de dépendances généré : $DEP_FILE"
echo "  → Copiez le contenu dans votre pom.xml <dependencies> section"
echo ""
echo "=== Utilisation dans pom.xml ==="
echo ""
echo "Ajoutez ceci dans la section <dependencies> de votre pom.xml :"
echo ""
head -20 "$DEP_FILE"
echo "  ..."
echo "</dependencies>"
