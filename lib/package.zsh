#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h:h}
ARCHIVE=goodnotes-reader-mcp.tar.gz
binary=${1:?Usage: package.zsh BINARY OUTPUT_FOLDER}
output=${2:?Usage: package.zsh BINARY OUTPUT_FOLDER}

stage=$(mktemp -d)
trap "rm -rf ${(q)stage}" EXIT
mkdir -p "$stage/bin" "$stage/lib" "$output"
cp "$binary" "$stage/bin/GoodnotesReader"
cp "$ROOT/lib/common.zsh" "$stage/lib/"
for item in get.sh install.sh update.sh uninstall.sh plugin .claude-plugin Resources LICENSE README.md; do
  cp -R "$ROOT/$item" "$stage/"
done

COPYFILE_DISABLE=1 tar -czf "$output/$ARCHIVE" -C "$stage" .
cp "$ROOT/get.sh" "$output/"
cd "$output"
shasum -a 256 "$ARCHIVE" > "$ARCHIVE.sha256"
