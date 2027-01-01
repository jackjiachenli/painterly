#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

app=build/Painterly.app

swift build -c release
products=$(swift build -c release --show-bin-path)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp scripts/Info.plist "$app/Contents/"
cp "$products/Painterly" "$app/Contents/MacOS/"
cp -R "$products/Painterly_Painterly.bundle" "$app/Contents/Resources/"

# "-" signs without a certificate. That's enough for the Mac that built the app,
# but Gatekeeper blocks it if someone else downloads it.
codesign --force --sign - "$app"

echo "Built $app"
