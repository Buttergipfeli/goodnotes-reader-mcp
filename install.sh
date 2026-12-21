#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
BUILD_DIR=${BUILD_DIR:-$ROOT/.build}
CODESIGN_IDENTITY=${CODESIGN_IDENTITY:--}
APP="$HOME/Applications/GoodnotesReader.app"

swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_DIR"

mkdir -p "$APP/Contents/MacOS"
cp "$BUILD_DIR/release/GoodnotesReader" "$APP/Contents/MacOS/GoodnotesReader"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
codesign --force --options runtime --sign "$CODESIGN_IDENTITY" \
  --entitlements "$ROOT/Resources/GoodnotesReader.entitlements" "$APP"

open "$APP"
