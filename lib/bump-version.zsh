#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h:h}
PLUGIN_JSON="$ROOT/plugin/.claude-plugin/plugin.json"

current=$(jq -r .version "$PLUGIN_JSON")
parts=(${(s:.:)current})
case ${1:-} in
  major) version="$((parts[1] + 1)).0.0" ;;
  minor) version="$parts[1].$((parts[2] + 1)).0" ;;
  patch) version="$parts[1].$parts[2].$((parts[3] + 1))" ;;
  *) print -u2 "Usage: bump-version.zsh major|minor|patch"; exit 64 ;;
esac

jq --arg version "$version" '.version = $version' "$PLUGIN_JSON" > "$PLUGIN_JSON.new"
mv "$PLUGIN_JSON.new" "$PLUGIN_JSON"
plutil -replace CFBundleShortVersionString -string "$version" "$ROOT/Resources/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$ROOT/Resources/Info.plist"
print "let appVersion = \"$version\"" > "$ROOT/Sources/GoodnotesReader/Version.swift"
print $version
