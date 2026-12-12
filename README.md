# RetroEject

[![CI et releases](https://github.com/youenchene/RetroEject/actions/workflows/release.yml/badge.svg)](https://github.com/youenchene/RetroEject/actions/workflows/release.yml)

[Télécharger la dernière version pour Apple Silicon](https://github.com/youenchene/RetroEject/releases/latest) · [Licence 0BSD](LICENSE)

Utilitaire Swift, AppKit et SwiftUI pour macOS 13 ou ultérieur. Lancez `dist/RetroEject.app` et cliquez sur le symbole d’éjection dans la barre des menus. Pour l’utiliser à chaque session, copiez l’app dans Applications et ajoutez-la aux éléments d’ouverture de macOS.

## Utilisation

1. Branchez une carte SD, une carte CompactFlash dans un lecteur USB ou une clé USB. Ouvrez **Réglages** pour voir les supports reconnus et les motifs de blocage.
2. Choisissez le volume dans le menu. Vous pouvez nettoyer puis éjecter, éjecter sans nettoyer ou annuler. Si macOS demande l’accès aux volumes amovibles, autorisez-le pour permettre le nettoyage.
3. **Mémoriser** associe le choix à l’UUID du volume et à la capacité physique. Sans UUID, le choix reste ponctuel. Les copies intégrales d’une carte peuvent avoir le même identifiant ; un reformatage peut le changer. Deux identifiants identiques détectés simultanément bloquent le nettoyage.
4. Dans **Réglages → Volumes**, choisissez **Sans règle** pour rétablir la question, **Automatique** ou **Interdit**, y compris hors connexion. Le menu permet aussi de passer une fois outre le nettoyage automatique.

**Intercepter les éjections** écoute les demandes de démontage via Disk Arbitration, y compris celles d’autres applications. macOS ne précise pas leur origine. RetroEject refuse la première demande avant de lancer sa propre éjection : le Finder peut signaler un volume occupé. Désactivez l’interception pour utiliser uniquement le menu. Une déconnexion physique ou un démontage forcé ne permet pas de garantir le nettoyage.

## Périmètre

- FAT/exFAT en écriture, média amovible et éjectable, USB externe ou lecteur SD, capacité physique de 128 milliards d’octets maximum, un seul volume monté. Les règles ne contournent pas ces contrôles. macOS ne distingue pas toujours une clé USB d’un petit disque se déclarant lui aussi amovible.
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

## Releases GitHub

Les PR vers `main` exécutent les tests et une compilation sans certificat. Sur `main`, après validation, GitHub Actions signe l’assistant et l’app avec Developer ID, soumet l’app puis le DMG à Apple pour notarisation, agrafe les tickets et publie `RetroEject.dmg`. Le premier tag reprend la version du `Info.plist` ; les suivants incrémentent le correctif. Pour une version mineure ou majeure, utiliser **Actions → Release → Run workflow** sur `main`.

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
