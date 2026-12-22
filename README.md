<img src="docs/RetroEject.png" width="112" align="right" alt="Icône de RetroEject : carte SD et symbole d’éjection">

# RetroEject

[![Tests et publication](https://github.com/youenchene/RetroEject/actions/workflows/release.yml/badge.svg)](https://github.com/youenchene/RetroEject/actions/workflows/release.yml)

[Télécharger la dernière version pour Apple Silicon](https://github.com/youenchene/RetroEject/releases/latest) · [Licence 0BSD](LICENSE)

RetroEject supprime les fichiers cachés créés par macOS avant d’éjecter une carte SD, une carte CompactFlash ou une clé USB. Sur un Amiga, un C64 ou une console rétro, vous retrouvez vos jeux sans les entrées `._` qui encombrent la liste.

## Installation

La version distribuée nécessite un Mac avec puce Apple et macOS 13 ou ultérieur.

1. [Téléchargez RetroEject.dmg](https://github.com/youenchene/RetroEject/releases/latest/download/RetroEject.dmg), ouvrez-le et faites glisser **RetroEject** dans **Applications**.
2. Lancez RetroEject depuis **Applications**. Le symbole ⏏ apparaît dans la barre des menus, en haut de l’écran. L’app reste absente du Dock.
3. Pour la lancer à chaque session, ajoutez-la aux éléments d’ouverture dans **Réglages Système → Général**.

Pour mettre l’app à jour, quittez-la depuis le menu ⏏ avant de remplacer la version installée.

## Utilisation

1. Branchez une carte SD, une carte CompactFlash dans un lecteur USB ou une clé USB. Ouvrez **Réglages** pour voir les supports reconnus et les motifs de blocage.
2. Choisissez le volume dans le menu. Vous pouvez nettoyer puis éjecter, éjecter sans nettoyer ou annuler. Si macOS demande l’accès aux volumes amovibles, autorisez-le pour permettre le nettoyage.
3. **Mémoriser** associe le choix à l’UUID du volume et à la capacité physique. Sans UUID, le choix reste ponctuel. Les copies intégrales d’une carte peuvent avoir le même identifiant ; un reformatage peut le changer. Deux identifiants identiques détectés simultanément bloquent le nettoyage.
4. Pendant le nettoyage, une roue tourne à la place du symbole ⏏. Avant de retirer le support, vérifiez que le menu confirme son éjection.

Dans **Réglages → Volumes**, vous pouvez modifier les choix mémorisés même si le support est débranché :

| Choix | Comportement |
|---|---|
| Sans règle | Demander confirmation à chaque éjection. |
| Automatique | Nettoyer avant l’éjection. Le menu permet de sauter le nettoyage une fois. |
| Interdit | Ne jamais nettoyer ce volume, même en mode approfondi. |

**Intercepter les éjections** écoute les demandes de démontage via Disk Arbitration, y compris celles d’autres applications. macOS ne précise pas leur origine. RetroEject refuse la première demande avant de lancer sa propre éjection : le Finder peut signaler un volume occupé. Désactivez l’interception pour utiliser uniquement le menu. Une déconnexion physique ou un démontage forcé ne permet pas de garantir le nettoyage.

## Supports compatibles et fichiers supprimés

**La suppression est définitive.** Vérifiez la liste dans **Réglages → Fichiers à nettoyer** avant d’activer le nettoyage automatique.

- RetroEject accepte les supports USB externes et les cartes SD que macOS déclare amovibles et éjectables. Le support doit être accessible en écriture, formaté en FAT ou exFAT, avec un seul volume monté et une capacité physique de **128 Go maximum**. Les règles ne contournent pas ces contrôles. macOS ne distingue pas toujours une clé USB d’un petit disque se déclarant lui aussi amovible.
- Suppression définitive de `.DS_Store` et des fichiers `._*` avec signature AppleDouble (qui peuvent contenir des ressources Mac). Les noms cachés personnalisés correspondent à des fichiers exacts, jamais à des dossiers.
- À la racine uniquement : suppression du contenu et des dossiers `.Spotlight-V100` et `.fseventsd` ; `.Trashes` et `.TemporaryItems` uniquement si vides. Les liens symboliques ne sont pas suivis. macOS peut protéger ou recréer certaines métadonnées.
- Si macOS protège ou utilise `.Spotlight-V100` ou `.fseventsd`, le nettoyage se poursuit et le menu indique les dossiers restants après éjection. En cas d’échec, les suppressions déjà effectuées restent effectives. Pour éjecter sans autre suppression, utilisez le menu.

## Nettoyage approfondi et éjection

Copiez l’app dans `/Applications`, lancez-la puis choisissez **Nettoyage approfondi et éjection…** sous le nom du support. Ce choix ponctuel est indépendant des règles automatiques. Il est indisponible sur les supports interdits ou quand les deux dossiers sont décochés.

Au premier usage, autorisez l’assistant dans **Réglages Système → Général → Ouverture et extensions**, puis réessayez si nécessaire. Pour le retirer, choisissez **Désinstaller l’assistant…** dans le menu. Désinstallez-le avant de déplacer l’app.

Le nettoyage ordinaire s’exécute avec vos droits. L’assistant vérifie à nouveau le support et ne traite que les dossiers activés à sa racine : `.Spotlight-V100` (tentative de désactivation persistante de l’indexation avec `mdutil -i off`) et `.fseventsd`. L’éjection suit immédiatement. Le bilan du menu indique les échecs détectés avant démontage ; macOS peut encore recréer les dossiers. Pour réactiver Spotlight après reconnexion : `sudo mdutil -i on "/Volumes/NOM_DU_SUPPORT"`.

## Compilation et vérification

`./build.sh` construit et signe l’app et l’assistant pour l’architecture du Mac avec les outils de ligne de commande Apple et un certificat Developer ID Application. `SIGN_IDENTITY=- ./build.sh` permet une compilation locale sans mode approfondi. `swift test` nécessite XCTest (Xcode complet). Les tests utilisent des répertoires temporaires et des caractéristiques de supports simulées.

Pour valider sur matériel, utilisez une carte de test FAT avec une copie de quelques jeux. Essayez d’abord l’annulation, puis le nettoyage depuis le menu. Contrôlez les fichiers sur la machine cible, puis essayez le Finder et la mémorisation après reconnexion.

L’icône macOS est fournie dans `RetroEject.icns`. Pour la recréer à partir du dessin Swift, exécutez `swift scripts/render-icon.swift` à la racine du dépôt, puis relancez `./build.sh`.

## Publication sur GitHub

Chaque proposition de modification de `main` déclenche les tests et une compilation sans certificat. Après intégration dans `main`, GitHub Actions signe l’assistant et l’app avec Developer ID, soumet l’app puis l’image disque à Apple pour notarisation, joint les tickets et publie `RetroEject.dmg`. La première version reprend le numéro du fichier `Info.plist` ; les suivantes incrémentent le numéro de correctif. Pour une version mineure ou majeure, utilisez **Actions → Release → Run workflow** sur `main`.

Si vous avez déjà compilé et signé le DMG localement, joignez-le à un brouillon de version. Dans **Actions → Notarize locally signed DMG**, indiquez l’identifiant numérique du fichier GitHub et sa somme SHA‑256. Une fois la notarisation acceptée, exécutez `xcrun stapler staple dist/RetroEject.dmg` puis `xcrun stapler validate dist/RetroEject.dmg`. Remplacez le DMG du brouillon par celui qui contient le ticket avant de publier.

Configurer les secrets Actions du dépôt avant la première publication :

| Secret | Valeur |
|---|---|
| `APPLE_CERTIFICATE` | Export `.p12` du certificat Developer ID Application avec sa clé privée, encodé en base64 |
| `APPLE_CERTIFICATE_PASSWORD` | Mot de passe du fichier `.p12` |
| `APPLE_SIGNING_IDENTITY` | Nom complet de l’identité Developer ID Application |
| `APPLE_ID` | Adresse du compte Apple |
| `APPLE_TEAM_ID` | Identifiant de l’équipe Apple Developer |
| `APPLE_APP_PASSWORD` | Mot de passe d’application pour la notarisation |

Si un secret manque, les tests restent actifs et la publication automatique est ignorée. Un lancement manuel signale alors une erreur.
