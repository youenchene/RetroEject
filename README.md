<img src="docs/RetroEject.png" width="112" align="right" alt="RetroEject icon: an SD card with an eject symbol">

# RetroEject

[![Tests and releases](https://github.com/youenchene/RetroEject/actions/workflows/release.yml/badge.svg)](https://github.com/youenchene/RetroEject/actions/workflows/release.yml)

[Download for Apple Silicon](https://github.com/youenchene/RetroEject/releases/latest/download/RetroEject.dmg) · [Release notes](https://github.com/youenchene/RetroEject/releases/latest) · [0BSD license](LICENSE)

RetroEject removes hidden macOS files from SD cards, CompactFlash cards and USB drives before ejection. It keeps `._` entries out of game lists on retro computers and consoles such as the Amiga and Commodore 64.

## Installation

The downloadable app requires an Apple Silicon Mac running macOS 13 or later. The interface is in French. This guide includes the labels you’ll see in the app.

1. Open [RetroEject.dmg](https://github.com/youenchene/RetroEject/releases/latest/download/RetroEject.dmg) and drag **RetroEject** to **Applications**.
2. Launch RetroEject from **Applications**. Look for ⏏ in the menu bar. The app has no Dock icon.
3. To start RetroEject at login, add it to your login items in **System Settings → General**.

To update, quit RetroEject from the ⏏ menu before replacing the installed app.

## Clean and eject a card

1. Insert an SD card, a CompactFlash card in a USB reader, or a USB drive. Open **Réglages** (Settings) to see detected media and why any volumes are blocked.
2. Select the volume in the ⏏ menu. Choose **Nettoyer et éjecter** (clean and eject), **Éjecter sans nettoyer** (eject without cleaning), or **Annuler** (cancel). Allow access to removable volumes if macOS asks.
3. To remember your choice, check **Mémoriser ce choix pour ce volume**. RetroEject uses the volume UUID and physical capacity. Without a UUID, the choice applies only once. Reformatting can change the UUID, and cloned cards can share one. RetroEject blocks cleanup if two connected volumes share the same identifier.
4. A spinner replaces ⏏ during cleanup. Wait for the menu to confirm ejection before removing the card.

Change saved rules under **Réglages → Volumes**, even when a card is disconnected.

| Setting | Behavior |
|---|---|
| Sans règle | Ask before each ejection. |
| Automatique | Clean before ejection. You can skip cleanup once from the menu. |
| Interdit | Never clean this volume, including with deep cleaning. |

**Intercepter les éjections** monitors unmount requests through Disk Arbitration. macOS does not identify which app sent the request. RetroEject declines the initial request and starts a separate ejection, so Finder may report that the volume is busy. Turn interception off to use only the menu bar. Forced unmounts and physical disconnection can bypass cleanup.

## Supported media and deletion rules

RetroEject accepts writable FAT or exFAT media that macOS identifies as removable and ejectable over external USB or an SD reader. The **physical device must be 128 GB or smaller** and have only one mounted volume. Saved rules cannot override these checks. Some small external disks identify themselves as removable, just like USB sticks.

**Deletion is permanent.** Review **Réglages → Fichiers à nettoyer** before enabling automatic cleanup.

| Item | What RetroEject removes |
|---|---|
| `.DS_Store` | Matching files throughout the volume. |
| `._*` | Only files with an AppleDouble signature. They can contain Mac resource forks. |
| `.Spotlight-V100`, `.fseventsd` | These directories and their contents at the volume root only. |
| `.Trashes`, `.TemporaryItems` | Only empty directories at the volume root. |
| Custom hidden names | Files matching the exact name. Custom rules cannot delete directories. |

RetroEject skips symbolic links. If macOS protects or uses a system directory, cleanup continues and the menu reports what remains. An error cannot undo earlier deletions. You can eject without further cleanup from the menu.

## Deep cleaning

Choose **Nettoyage approfondi et éjection…** under the volume name. This is a one-time action. It is unavailable for blocked volumes or when both system directories are disabled.

On first use, approve the helper in **System Settings → General → Login Items & Extensions**, then try again if prompted. To remove the helper, select **Désinstaller l’assistant…** before moving the app.

Standard cleanup runs with your permissions. The privileged helper checks the device again and processes only the selected root directories. If `.Spotlight-V100` is selected, it also tries to turn off Spotlight indexing persistently on that volume. It can remove `.fseventsd` if selected. RetroEject then ejects the volume and reports any problems. macOS can recreate these directories.

To turn indexing back on, reconnect the card and replace `CARD_NAME` with its volume name:

```sh
sudo mdutil -i on "/Volumes/CARD_NAME"
```

## Build and test

Run `./build.sh` with Apple’s command-line tools and a Developer ID Application certificate to sign the app and helper for your Mac’s architecture. The result is `dist/RetroEject.app`. For a local build without deep cleaning, run `SIGN_IDENTITY=- ./build.sh`.

Run `swift test` with full Xcode and XCTest. The tests use temporary directories and simulated device properties. For hardware testing, use a spare FAT card with copies of a few games. Test cancellation first, then clean from the menu and inspect the files on the target device. Reconnect the card to check saved rules and Finder ejection.

To regenerate `RetroEject.icns` from its Swift drawing, run `swift scripts/render-icon.swift` from the repository root, then rebuild.

## Publish a GitHub release

Pull requests to `main` run tests and build without a signing certificate. On pushes to `main`, GitHub Actions signs the helper and app, submits the app and disk image to Apple for notarization, staples the tickets, and publishes `RetroEject.dmg`. The first release uses the version in `Info.plist`. Later releases increment the patch number. For a minor or major version, use **Actions → Release → Run workflow** on `main`.

For a locally signed DMG, upload it to a draft release. Run **Actions → Notarize locally signed DMG** with the numeric GitHub asset ID and SHA-256 checksum. After Apple accepts the submission, run `xcrun stapler staple dist/RetroEject.dmg` and `xcrun stapler validate dist/RetroEject.dmg`. Replace the draft asset with the stapled DMG before publishing.

Configure these repository secrets for automatic releases:

| Secret | Value |
|---|---|
| `APPLE_CERTIFICATE` | Base64-encoded `.p12` export of the Developer ID Application certificate and private key |
| `APPLE_CERTIFICATE_PASSWORD` | Password for the `.p12` file |
| `APPLE_SIGNING_IDENTITY` | Full Developer ID Application identity name |
| `APPLE_ID` | Apple Account email address |
| `APPLE_TEAM_ID` | Apple Developer team ID |
| `APPLE_APP_PASSWORD` | App-specific password for notarization |

If a secret is missing, tests still run. Automatic publication is skipped and manual release runs report an error.
