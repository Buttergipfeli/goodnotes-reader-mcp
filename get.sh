#!/bin/zsh
set -euo pipefail

RELEASES=${GOODNOTES_READER_RELEASES:-https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases}
FOLDER=${GOODNOTES_READER_FOLDER:-$HOME/.goodnotes-reader-mcp}
VERSION=${GOODNOTES_READER_VERSION:-latest}
ARCHIVE=goodnotes-reader-mcp.tar.gz

stop() { print -r -- "$1"; exit 1 }

main() {
  [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]] || stop "Goodnotes Reader needs a Mac with Apple silicon."
  [[ ! -e $FOLDER/.git ]] || stop "$FOLDER is a git clone. Update it with $FOLDER/update.sh, or uninstall it and delete the folder first."
  [[ ! -e $FOLDER || -f $FOLDER/get.sh || -z "$(ls -A "$FOLDER")" ]] || stop "$FOLDER already contains other files. Choose another folder with GOODNOTES_READER_FOLDER."

  local url=$RELEASES/download/$VERSION
  [[ $VERSION != latest ]] || url=$RELEASES/latest/download
  local stage=$(mktemp -d)
  trap "rm -rf ${(q)stage}" EXIT

  print -P "%B==> Downloading Goodnotes Reader ($VERSION)%b"
  curl -fsSL -o "$stage/$ARCHIVE" "$url/$ARCHIVE" && curl -fsSL -o "$stage/$ARCHIVE.sha256" "$url/$ARCHIVE.sha256" \
    || stop "Download failed: $url/$ARCHIVE"
  (cd "$stage" && shasum -a 256 -c --status "$ARCHIVE.sha256") || stop "The download is damaged. Please try again."

  mkdir -p "$stage/new" "$FOLDER"
  tar -xzf "$stage/$ARCHIVE" -C "$stage/new"
  for entry in "$stage/new"/*(DN); do
    rm -rf "$FOLDER/${entry:t}"
    mv "$entry" "$FOLDER/"
  done
  rm -rf "$stage"
  exec "$FOLDER/install.sh" "$@"
}

main "$@"
