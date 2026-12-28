#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/verify.XXXXXX")
volume="$stage/mounted"
home="$stage/home"
mkdir "$home"
pid=''
mounted=0
cleanup() {
    if [[ -n "$pid" ]]; then
        kill -TERM "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    if [[ "$mounted" == 1 ]]; then hdiutil detach "$volume" || return 1; fi
    rm -rf "$stage"
}
trap cleanup EXIT
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$volume" dist/OneBar-1.1.0-arm64.dmg
mounted=1
[[ "$(readlink "$volume/Applications")" == /Applications ]]
codesign --verify --deep --strict --verbose=2 "$volume/OneBar.app"
diff -qr dist/OneBar.app "$volume/OneBar.app"
echo "PASS image matches app, Applications link, code signature"
# Test the signed executable on the read-only image with isolated app support.
env HOME="$home" CFFIXED_USER_HOME="$home" "$volume/OneBar.app/Contents/MacOS/OneBar" &
pid=$!
sleep 2
kill -0 "$pid"
diff -qr Resources/Workflows "$home/Library/Application Support/OneBar/Workflows"
echo "PASS release launch and first-run workflows"
