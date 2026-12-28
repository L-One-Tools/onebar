#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
cache="$PWD/.build/modules"
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/OneBar.app"
res="$app/Contents/Resources"
icons="$stage/OneBar.iconset"
mkdir -p "$res" "$app/Contents/MacOS" "$icons"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$res/"
cp -R Resources/Workflows "$res/"
for n in 16 32 128 256 512; do
    sips -z "$n" "$n" Resources/OneBar.png --out "$icons/icon_${n}x${n}.png" >/dev/null
    sips -z "$((2*n))" "$((2*n))" Resources/OneBar.png --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$res/OneBar.icns"
swiftc -target arm64-apple-macosx14.0 -module-cache-path "$cache" -O -whole-module-optimization     Sources/*.swift -o "$app/Contents/MacOS/OneBar"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict --deep --verbose=2 "$app"
if [[ -e dist/OneBar.app ]]; then
    [[ "$(plutil -extract CFBundleIdentifier raw dist/OneBar.app/Contents/Info.plist)" == com.l-one.onebar.mac ]]
    mv dist/OneBar.app "$stage/previous.app"
fi
mv "$app" dist/
echo "Built $PWD/dist/OneBar.app"
