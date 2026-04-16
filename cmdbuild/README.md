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

---

## Réutiliser les JARs du WAR comme dépendances Maven

Le WAR contient dans `WEB-INF/lib/` tous les JARs déjà compilés de CMDBuild et
ses dépendances tierces. L'idée est de les exposer à Maven pour éviter toute
recompilation ou téléchargement.

Deux approches sont disponibles selon votre contexte :

---

### Approche A — Installer dans `~/.m2` (recommandée, nécessite Maven)

Installe chaque JAR dans votre dépôt Maven local. Une fois fait, Maven les trouve
comme n'importe quelle dépendance déclarée dans un `pom.xml`.

```bash
./06_install_jars_to_m2.sh cmdbuild.war org.cmdbuild 3.4
```

Le script génère automatiquement un fichier `war-dependencies.xml` contenant le
bloc `<dependencies>` à coller dans votre `pom.xml`.

Puis dans votre `pom.xml` :
```xml
<dependencies>
    <dependency>
        <groupId>org.cmdbuild</groupId>
        <artifactId>cmdbuild-core</artifactId>
        <version>3.4</version>
    </dependency>
    <!-- ... autres JARs générés par le script ... -->
</dependencies>
```

Recompiler ensuite **uniquement votre module** :
```bash
mvn install -pl mon-module-ui -DskipTests
```

---

### Approche B — Dépôt fichier dans Git (sans Maven requis, partageable)

Crée un dépôt Maven au format `file://` directement dans le projet. Ce dossier
peut être commité dans Git pour que toute l'équipe en bénéficie sans installation.

```bash
./07_local_repo.sh cmdbuild.war ./war-repo org.cmdbuild 3.4
```

Puis déclarer le dépôt dans votre `pom.xml` :
```xml
<repositories>
    <repository>
        <id>war-local</id>
        <name>JARs extraits du WAR CMDBuild</name>
        <url>file://${project.basedir}/war-repo</url>
    </repository>
</repositories>

<dependencies>
    <!-- contenu de war-repo/dependencies-snippet.xml généré par le script -->
</dependencies>
```

Puis commiter le dépôt pour partager avec l'équipe :
```bash
git add war-repo/
git commit -m "chore: dépôt Maven local extrait du WAR CMDBuild"
```

---

### Inspecter les JARs sans rien installer (audit)

Avant d'utiliser les scripts 06 ou 07, vous pouvez auditer le contenu du WAR et
obtenir un aperçu des coordonnées Maven détectées :

```bash
./08_generate_pom_deps.sh cmdbuild.war org.cmdbuild 3.4
```

Produit un rapport dans le terminal et un fichier `pom-dependencies-snippet.xml`.

---

### Résumé — Workflow complet avec JARs du WAR

```bash
# 1. Auditer le WAR
./08_generate_pom_deps.sh cmdbuild.war org.cmdbuild 3.4

# 2. Installer les JARs dans ~/.m2
./06_install_jars_to_m2.sh cmdbuild.war org.cmdbuild 3.4

# 3. Ajouter le contenu de war-dependencies.xml dans votre pom.xml

# 4. Compiler uniquement votre module (pas le reste de CMDBuild)
mvn install -pl mon-module-ui -DskipTests -o
#                                          └─ offline : Maven ne tente pas
#                                             de vérifier les versions réseau
```

---

## Prérequis des scripts

| Outil | Usage | Installation |
|-------|-------|--------------|
| `unzip` / `zip` | Extraction / repackaging WAR | `sudo apt-get install zip unzip` |
| `rsync` | Synchronisation déploiement | `sudo apt-get install rsync` |
| `inotify-tools` | Surveillance fichiers (Linux) | `sudo apt-get install inotify-tools` |
| `fswatch` | Surveillance fichiers (macOS) | `brew install fswatch` |
| `curl` | Rechargement contexte Tomcat | Disponible par défaut |
| `mvn` | Installation JARs dans ~/.m2 | `sudo apt-get install maven` |

---

## Scripts disponibles

| Script | Description |
|--------|-------------|
| `01_extract_war.sh` | Extraire le WAR dans un répertoire |
| `02_repackage_war.sh` | Repackager le répertoire en WAR |
| `03_deploy_exploded.sh` | Déployer en mode exploded dans Tomcat |
| `04_watch_ui.sh` | Surveiller et synchroniser les modifications UI |
| `05_patch_war.sh` | Patcher un fichier précis dans le WAR |
| `06_install_jars_to_m2.sh` | Installer les JARs du WAR dans `~/.m2` |
| `07_local_repo.sh` | Créer un dépôt Maven fichier partageable en Git |
| `08_generate_pom_deps.sh` | Inspecter les JARs et générer un snippet `pom.xml` |
