#!/bin/bash
set -euo pipefail
umask 077
[[ "$(uname -m)" == arm64 ]]
keychain="$RUNNER_TEMP/retroeject.keychain-db"
cert="$RUNNER_TEMP/retroeject.p12"
password=$(openssl rand -hex 32)
trap 'rm -f "$cert"; security delete-keychain "$keychain" || true' EXIT
printf '%s' "$APPLE_CERTIFICATE" | base64 -D > "$cert"
security create-keychain -p "$password" "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$cert" -k "$keychain" -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
rm -f "$cert"
unset APPLE_CERTIFICATE APPLE_CERTIFICATE_PASSWORD
umask 022
SIGN_TIMESTAMP=--timestamp ./build.sh
app=dist/RetroEject.app
codesign --verify --deep --strict "$app"
notarize() {
  xcrun notarytool submit "$1" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait --timeout 15m
  xcrun stapler staple "$2"
  xcrun stapler validate "$2"
}
ditto -c -k --keepParent "$app" "$RUNNER_TEMP/RetroEject.zip"
notarize "$RUNNER_TEMP/RetroEject.zip" "$app"
spctl --assess --type execute "$app"
stage=$(mktemp -d "$RUNNER_TEMP/image.XXXXXX")
ditto "$app" "$stage/RetroEject.app"
ln -s /Applications "$stage/Applications"
dmg=dist/RetroEject.dmg
hdiutil create -volname RetroEject -srcfolder "$stage" -format UDZO "$dmg"
codesign --timestamp --sign "$SIGN_IDENTITY" "$dmg"
notarize "$dmg" "$dmg"
codesign --verify --strict "$dmg"
