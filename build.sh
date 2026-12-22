#!/bin/zsh
set -eu
cd "${0:A:h}"
target="$(uname -m)-apple-macosx13.0"
mkdir -p .build/local
swiftc -target "$target" -O -whole-module-optimization -emit-module -emit-object \
    -module-name Core Sources/Core/*.swift -emit-module-path .build/local/Core.swiftmodule \
    -o .build/local/Core.o
app=".build/local/RetroEject.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Library/LaunchDaemons" "$app/Contents/Resources"
cp RetroEject.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
cp fr.retroeject.helper.plist "$app/Contents/Library/LaunchDaemons/"
identity="${SIGN_IDENTITY:-Developer ID Application}"
timestamp="${SIGN_TIMESTAMP:---timestamp=none}"
swiftc -target "$target" -O -I .build/local Helper/main.swift Sources/RetroEject/Volume.swift \
    .build/local/Core.o -o "$app/Contents/MacOS/RetroEjectHelper"
codesign --force --options runtime "$timestamp" --sign "$identity" --identifier fr.retroeject.helper \
    "$app/Contents/MacOS/RetroEjectHelper"
swiftc -target "$target" -O -I .build/local Sources/RetroEject/*.swift .build/local/Core.o \
    -o "$app/Contents/MacOS/RetroEject"
codesign --force --options runtime "$timestamp" --sign "$identity" "$app"
codesign --verify --strict "$app"
mkdir -p dist
ditto "$app" dist/RetroEject.app
codesign --verify --strict dist/RetroEject.app
echo "dist/RetroEject.app"
