# Modification de l'IHM CMDBuild sans recompilation Maven

Ce répertoire contient des scripts shell pour modifier l'interface graphique (IHM)
de CMDBuild directement dans le fichier WAR — **sans recompiler les sources Java avec Maven**.

## Principe

Un fichier `.war` est une archive ZIP standard. Il contient :
- `WEB-INF/lib/` : les JARs Java (ne pas toucher)
- `WEB-INF/classes/` : les classes compilées (ne pas toucher)
- Tout le reste : ressources UI (HTML, JSP, JS, CSS, images, etc.)

Les ressources UI peuvent être modifiées directement, sans aucune compilation.

---

## Workflows disponibles

### Workflow 1 — Modification rapide d'un ou deux fichiers (patch direct)

Pour modifier un fichier précis dans le WAR sans extraire toute l'archive :

```bash
./05_patch_war.sh cmdbuild.war ./mon-nouveau-logo.png images/logo.png
./05_patch_war.sh cmdbuild.war ./custom.css css/custom.css
```

Puis redéployez le WAR dans Tomcat.

---

### Workflow 2 — Développement itératif (mode exploded)

Pour modifier librement l'IHM avec rechargement immédiat :

**Étape 1 : Extraire le WAR**
```bash
./01_extract_war.sh cmdbuild.war ./cmdbuild-exploded
```

**Étape 2 : Déployer en mode exploded dans Tomcat**
```bash
./03_deploy_exploded.sh ./cmdbuild-exploded /opt/tomcat/webapps cmdbuild
```
Tomcat sert les fichiers directement depuis le dossier — toute modification
est visible immédiatement sans redémarrage.

**Étape 3 : Surveiller et synchroniser les modifications**
```bash
./04_watch_ui.sh ./cmdbuild-exploded /opt/tomcat/webapps/cmdbuild
```

**Étape 4 : Repackager le WAR final pour la production**
```bash
./02_repackage_war.sh ./cmdbuild-exploded ./cmdbuild-modified.war
```

---

### Workflow 3 — Modification en lot puis repackaging

**Extraire → modifier → repackager :**
```bash
# 1. Extraire
./01_extract_war.sh cmdbuild.war ./cmdbuild-exploded

# 2. Modifier vos fichiers UI dans ./cmdbuild-exploded/
#    Exemple : éditer JS, CSS, images, templates...
vim ./cmdbuild-exploded/javascript/cmdbuild/view/main/MainPanel.js
vim ./cmdbuild-exploded/css/cmdbuild.css

# 3. Repackager
./02_repackage_war.sh ./cmdbuild-exploded ./cmdbuild-v2.war

# 4. Déployer dans Tomcat
cp ./cmdbuild-v2.war /opt/tomcat/webapps/cmdbuild.war
```

---

## Structure typique d'un WAR CMDBuild

```
cmdbuild-exploded/
├── index.jsp                         ← Page d'entrée
├── css/                              ← Feuilles de style
│   └── cmdbuild.css
├── images/                           ← Images / icônes
├── javascript/                       ← Fichiers JavaScript
│   └── cmdbuild/
│       ├── view/                     ← Composants Ext JS (vues)
│       ├── model/                    ← Modèles de données
│       └── store/                   ← Stores Ext JS
├── WEB-INF/
│   ├── web.xml                       ← Config servlet
│   ├── lib/                          ← JARs Java (ne pas modifier)
│   └── classes/                      ← Classes compilées (ne pas modifier)
└── META-INF/
    └── MANIFEST.MF
```

> **Note :** CMDBuild utilise [Sencha Ext JS](https://www.sencha.com/products/extjs/).
> Les fichiers JS dans `javascript/cmdbuild/` définissent les composants de l'IHM.
> Ils peuvent être modifiés directement si le WAR n'utilise pas de build minifié.
> Pour un build minifié, voir ci-dessous.

---

## Gestion du build minifié (Sencha CMD)

Si le WAR contient un build minifié (`app.js` ou `app-all.js` de grande taille),
les sources lisibles se trouvent dans les archives sources CMDBuild.

Dans ce cas, deux approches sont possibles :

### Option A : Override CSS uniquement (sans recompilation)
Ajouter une feuille de style CSS supplémentaire dans `index.jsp` ou `WEB-INF/tiles/` :
```html
<link rel="stylesheet" type="text/css" href="css/custom-override.css">
```
Puis patcher le WAR avec `05_patch_war.sh`.

### Option B : Recompiler uniquement le frontend (Sencha CMD)
```bash
# Installer Sencha CMD
# Depuis le répertoire source du module UI cmdbuild :
sencha app build
# Puis copier le build dans le répertoire exploded
```
Cette approche ne nécessite **pas** de recompiler Java/Maven.

---

## Prérequis des scripts

| Outil | Usage | Installation |
|-------|-------|--------------|
| `unzip` / `zip` | Extraction / repackaging WAR | `sudo apt-get install zip unzip` |
| `rsync` | Synchronisation déploiement | `sudo apt-get install rsync` |
| `inotify-tools` | Surveillance fichiers (Linux) | `sudo apt-get install inotify-tools` |
| `fswatch` | Surveillance fichiers (macOS) | `brew install fswatch` |
| `curl` | Rechargement contexte Tomcat | Disponible par défaut |

---

## Scripts disponibles

| Script | Description |
|--------|-------------|
| `01_extract_war.sh` | Extraire le WAR dans un répertoire |
| `02_repackage_war.sh` | Repackager le répertoire en WAR |
| `03_deploy_exploded.sh` | Déployer en mode exploded dans Tomcat |
| `04_watch_ui.sh` | Surveiller et synchroniser les modifications UI |
| `05_patch_war.sh` | Patcher un fichier précis dans le WAR |
