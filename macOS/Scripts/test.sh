#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/test.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/OneBarChecks.app"
ditto dist/OneBar.app "$app"
plutil -replace CFBundleIdentifier -string com.l-one.onebar.integration "$app/Contents/Info.plist"
swiftc -target arm64-apple-macosx14.0 -module-cache-path .build/modules -D TESTING Sources/*.swift Tests/*.swift -o "$app/Contents/MacOS/OneBar"
codesign --force --sign - --timestamp=none "$app"
"$app/Contents/MacOS/OneBar"
