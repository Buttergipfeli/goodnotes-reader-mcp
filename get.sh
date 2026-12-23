#!/bin/zsh
set -euo pipefail

RELEASES=${GOODNOTES_READER_RELEASES:-https://github.com/Buttergipfeli/goodnotes-reader-mcp/releases}
ARCHIVE=goodnotes-reader-mcp.tar.gz

usage() {
  print "Usage: get.sh [--folder FOLDER] [--version VERSION] [INSTALL OPTIONS]"
  print
  print "Downloads the ready-made Goodnotes Reader and installs it. Needs no Xcode and no git."
  print -- "--folder   where to keep the scripts for updating and uninstalling, ~/.goodnotes-reader-mcp"
  print "           if you leave it out. The app itself always goes to ~/Applications."
  print -- "--version  a certain release, e.g. v0.5.0, the latest one if you leave it out."
  print
  print "Install options, in any order:"
  print "claude codex gemini antigravity opencode vscode cursor windsurf devin"
  print "           only these AI tools, or all for every one found. Without names you get a list."
  print -- "--exclude-shared  hides notebooks shared by or with you."
  print -- "--app-only        installs only the app and changes no AI tool."
}

stop() { print -r -- "$1"; exit 1 }

main() {
  local folder=$HOME/.goodnotes-reader-mcp version=latest options=()
  while (( $# )); do
    case $1 in
      -h|--help) usage; exit 0 ;;
      --folder|--version)
        [[ -n ${2:-} ]] || stop "$1 needs a value, see --help."
        if [[ $1 == --folder ]]; then folder=${2:A}; else version=v${2#v}; fi
        shift 2 ;;
      all|claude|codex|gemini|antigravity|opencode|vscode|cursor|windsurf|devin|--exclude-shared|--include-shared|--app-only)
        options+=("$1"); shift ;;
      *) stop "Unknown option: $1. Nothing was installed. To see all options, use --help." ;;
    esac
  done

  [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]] || stop "Goodnotes Reader needs a Mac with Apple silicon."
  [[ ! -e $folder/.git ]] || stop "$folder contains a version you built yourself. Update it with $folder/update.sh, or uninstall it and delete the folder first."
  [[ ! -e $folder || -f $folder/get.sh || -z "$(ls -A "$folder")" ]] || stop "$folder already contains other files. Choose another folder with --folder."

  local url=$RELEASES/download/$version
  [[ $version != latest ]] || url=$RELEASES/latest/download
  local stage=$(mktemp -d)
  trap "rm -rf ${(q)stage}" EXIT

  print -P "%B==> Downloading Goodnotes Reader ($version)%b"
  curl -fsSL -o "$stage/$ARCHIVE" "$url/$ARCHIVE" && curl -fsSL -o "$stage/$ARCHIVE.sha256" "$url/$ARCHIVE.sha256" \
    || stop "Download failed: $url/$ARCHIVE"
  (cd "$stage" && shasum -a 256 -c --status "$ARCHIVE.sha256") || stop "The download is damaged. Please try again."

  mkdir -p "$stage/new" "$folder"
  tar -xzf "$stage/$ARCHIVE" -C "$stage/new"
  for entry in "$stage/new"/*(DN); do
    rm -rf "$folder/${entry:t}"
    mv "$entry" "$folder/"
  done
  rm -rf "$stage"

  if [[ ! -t 0 ]] && { : < /dev/tty } 2>/dev/null; then exec < /dev/tty; fi
  exec "$folder/install.sh" "${options[@]}"
}

main "$@"
