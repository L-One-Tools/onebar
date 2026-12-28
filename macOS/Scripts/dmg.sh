#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
codesign --verify --strict --deep dist/OneBar.app
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/disk.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto dist/OneBar.app "$stage/OneBar.app"
ln -s /Applications "$stage/Applications"
image=dist/OneBar-1.1.0-arm64.dmg
hdiutil create -ov -fs HFS+ -format UDZO -volname OneBar -srcfolder "$stage" "$image"
hdiutil verify "$image"
shasum -a 256 "$image"
