#!/bin/bash
# Builds dist/LanguageShortcuts-Mac.zip. Needs the Xcode command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Language Shortcuts.app"
rm -rf build
mkdir -p dist build/icon.iconset "$app/Contents/MacOS" "$app/Contents/Resources"

for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos11.0" mac/main.swift -o "build/$arch" &
  pids="${pids:-} $!"
done
for pid in $pids; do wait "$pid"; done
lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/LanguageShortcuts"

for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon.png --out "build/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) assets/icon.png --out "build/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/icon.iconset -o "$app/Contents/Resources/icon.icns"
cp mac/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

"$app/Contents/MacOS/LanguageShortcuts" --selftest
ditto -c -k --keepParent "$app" dist/LanguageShortcuts-Mac.zip
echo "Build and self-test passed."
