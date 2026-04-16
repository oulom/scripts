#!/usr/bin/env bash
# Déploie le répertoire WAR extrait directement dans Tomcat en mode "exploded"
# (sans repackager le WAR). Tomcat recharge les ressources statiques à chaud.
#
# Usage : ./03_deploy_exploded.sh <dossier_exploded> [tomcat_webapps] [context_name]
#
# Exemple :
#   ./03_deploy_exploded.sh ./cmdbuild-exploded /opt/tomcat/webapps cmdbuild
#
# En mode exploded, Tomcat sert directement les fichiers depuis le dossier —
# toute modification de JS/CSS/HTML est visible sans redémarrage.

set -euo pipefail

EXPLODED_DIR="${1:-}"
TOMCAT_WEBAPPS="${2:-/opt/tomcat/webapps}"
CONTEXT_NAME="${3:-cmdbuild}"

if [[ -z "$EXPLODED_DIR" ]]; then
    echo "Usage: $0 <dossier_exploded> [tomcat_webapps] [context_name]"
    echo ""
    echo "Exemples :"
    echo "  $0 ./cmdbuild-exploded /opt/tomcat/webapps cmdbuild"
    echo "  $0 ./cmdbuild-exploded /var/lib/tomcat9/webapps cmdbuild"
    exit 1
fi

if [[ ! -d "$EXPLODED_DIR" ]]; then
    echo "ERREUR : Le répertoire '$EXPLODED_DIR' n'existe pas."
    echo "Lancez d'abord : ./01_extract_war.sh <fichier.war> $EXPLODED_DIR"
    exit 1
fi

if [[ ! -d "$TOMCAT_WEBAPPS" ]]; then
    echo "ERREUR : Le répertoire webapps Tomcat '$TOMCAT_WEBAPPS' n'existe pas."
    echo "Vérifiez le chemin d'installation de Tomcat."
    exit 1
fi

DEPLOY_TARGET="$TOMCAT_WEBAPPS/$CONTEXT_NAME"
EXPLODED_ABS=$(realpath "$EXPLODED_DIR")

echo "=== Déploiement exploded CMDBuild ==="
echo "Source      : $EXPLODED_ABS"
echo "Destination : $DEPLOY_TARGET"
echo "Contexte    : /$CONTEXT_NAME"
echo ""

# Supprimer l'ancien WAR éventuellement présent (Tomcat préfère le dossier)
WAR_IN_WEBAPPS="$TOMCAT_WEBAPPS/$CONTEXT_NAME.war"
if [[ -f "$WAR_IN_WEBAPPS" ]]; then
    echo "[INFO] Suppression du WAR existant : $WAR_IN_WEBAPPS"
    rm -f "$WAR_IN_WEBAPPS"
fi

# Copier (ou créer un lien symbolique) le répertoire exploded
if [[ -L "$DEPLOY_TARGET" ]]; then
    echo "[INFO] Le lien symbolique existe déjà, mise à jour..."
    ln -sfn "$EXPLODED_ABS" "$DEPLOY_TARGET"
elif [[ -d "$DEPLOY_TARGET" ]]; then
    echo "[INFO] Répertoire existant détecté — synchronisation avec rsync..."
    rsync -a --delete "$EXPLODED_ABS/" "$DEPLOY_TARGET/"
else
    echo "[INFO] Création du lien symbolique..."
    ln -s "$EXPLODED_ABS" "$DEPLOY_TARGET"
fi

echo "[OK] Déploiement terminé."
echo ""

# Optionnel : recharger le contexte Tomcat via manager si disponible
TOMCAT_MANAGER="${TOMCAT_MANAGER_URL:-}"
if [[ -n "$TOMCAT_MANAGER" ]]; then
    echo "=== Rechargement du contexte Tomcat ==="
    TOMCAT_USER="${TOMCAT_MANAGER_USER:-admin}"
    TOMCAT_PASS="${TOMCAT_MANAGER_PASS:-admin}"
    curl -s -u "$TOMCAT_USER:$TOMCAT_PASS" \
        "$TOMCAT_MANAGER/text/reload?path=/$CONTEXT_NAME" \
        && echo "[OK] Contexte rechargé." \
        || echo "[WARN] Rechargement automatique échoué — redémarrez Tomcat manuellement."
else
    echo "=== Information ==="
    echo "Pour recharger le contexte sans redémarrer Tomcat, définissez :"
    echo "  TOMCAT_MANAGER_URL=http://localhost:8080/manager"
    echo "  TOMCAT_MANAGER_USER=admin"
    echo "  TOMCAT_MANAGER_PASS=votre_mot_de_passe"
    echo ""
    echo "Ou rechargez manuellement :"
    echo "  curl -u admin:pass http://localhost:8080/manager/text/reload?path=/$CONTEXT_NAME"
fi

echo ""
echo "L'application est accessible à : http://localhost:8080/$CONTEXT_NAME"
echo "Les modifications UI sont prises en compte immédiatement (mode exploded)."
