#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

MINIMUM_MACOS=26
TESTED_MACOS=27
BUILD_DIR=${BUILD_DIR:-$ROOT/.build}
CODESIGN_IDENTITY=${CODESIGN_IDENTITY:--}
VSCODE_ENTRY='import json, sys; print(json.dumps({"name": sys.argv[1], "type": "stdio", "command": sys.argv[2], "args": ["mcp"]}))'
TARGETS=($TOOLS)
FAILURE="add manually: $SERVER mcp"
typeset -A CHANGES=(
  claude-code "claude plugin install $PLUGIN"
  claude-desktop "${CONFIG[claude-desktop]/#$HOME/~}"
  codex "codex mcp add (~/.codex/config.toml)"
  gemini "gemini mcp add -s user (~/.gemini/settings.json)"
  antigravity "agy mcp add or ${CONFIG[antigravity]/#$HOME/~}"
  opencode "opencode mcp add (${CONFIG[opencode]/#$HOME/~})"
  vscode "code --add-mcp (${CONFIG[vscode]/#$HOME/~})"
  cursor "${CONFIG[cursor]/#$HOME/~}"
  windsurf "${CONFIG[windsurf]/#$HOME/~}"
  devin "${CONFIG[devin]/#$HOME/~}"
)

usage() {
  print "Usage: install.sh [all | TARGET... | --app-only] [--exclude-shared | --include-shared]"
  print
  print "Installs Goodnotes Reader to ~/Applications, asks for read access to the Goodnotes"
  print "folder and registers its MCP server with the chosen AI tools. Without arguments you"
  print "pick the tools from a numbered list. \"all\" selects every tool found on this Mac."
  print -- "--app-only rebuilds the app and leaves the AI tools as they are."
  print -- "--exclude-shared hides notebooks shared with or by you from AI tools, --include-shared"
  print "shows them again (the default). Shared notebooks can contain text by other people."
  print "Edited JSON files keep a .goodnotes-reader.bak copy. Undo everything with uninstall.sh."
  print
  print_targets
}

register() {
  case $1 in
    claude-code)
      claude plugin marketplace add "$ROOT" >/dev/null 2>&1 || true
      claude plugin install "$PLUGIN" ;;
    codex) codex mcp add "$NAME" -- "$SERVER" mcp ;;
    gemini)
      gemini mcp remove -s user "$NAME" >/dev/null 2>&1 || true
      gemini mcp add -s user "$NAME" "$SERVER" mcp ;;
    antigravity)
      if has agy; then
        agy mcp add "$NAME" -- "$SERVER" mcp
      else
        edit_json add "$CONFIG[antigravity]" mcpServers
      fi ;;
    opencode) (cd "$HOME" && opencode mcp add "$NAME" -- "$SERVER" mcp) ;;
    vscode) code --add-mcp "$(/usr/bin/python3 -I -c "$VSCODE_ENTRY" "$NAME" "$SERVER")" ;;
    cursor) edit_json add "$CONFIG[cursor]" mcpServers type stdio ;;
    *) edit_json add "$CONFIG[$1]" mcpServers ;;
  esac
}

check_system() {
  autoload -Uz is-at-least
  if ! is-at-least $MINIMUM_MACOS "$(sw_vers -productVersion)"; then
    print "Goodnotes Reader needs macOS $MINIMUM_MACOS or later."
    exit 1
  fi
  if ! is-at-least $TESTED_MACOS "$(sw_vers -productVersion)"; then
    print "Warning: only tested on macOS $TESTED_MACOS, continuing anyway."
  fi
  if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" != 1 ]]; then
    print "Warning: Intel Macs are not supported, continuing anyway."
  fi
}

install_app() {
  check_system
  step "Building Goodnotes Reader"
  swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_DIR"
  mkdir -p "$APP/Contents/MacOS"
  rm -f "$SERVER"
  cp "$BUILD_DIR/release/GoodnotesReader" "$SERVER"
  cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
  plutil -replace GoodnotesReaderSource -string "$ROOT" "$APP/Contents/Info.plist"
  codesign --force --options runtime --sign "$CODESIGN_IDENTITY" \
    --entitlements "$ROOT/Resources/GoodnotesReader.entitlements" "$APP"
}

grant_access() {
  "$SERVER" access >/dev/null 2>&1 && return
  step "Click \"Grant Read Access\" in the dialog"
  open -W "$APP"
  case $("$SERVER" access || true) in
    full) ;;
    text-only) print "Text search works, page images need access to the whole Goodnotes folder. Run install.sh again to grant it." ;;
    *) print "No access to the Goodnotes folder. Run install.sh again."; exit 1 ;;
  esac
}

apply_shared_setting() {
  [[ -n $shared ]] || return 0
  "$SERVER" shared $shared
}

shared=""
arguments=()
for argument in "$@"; do
  case $argument in
    --exclude-shared) shared=off ;;
    --include-shared) shared=on ;;
    *) arguments+=("$argument") ;;
  esac
done
set -- "${arguments[@]}"

if [[ ${1:-} == --app-only ]]; then
  install_app
  grant_access
  apply_shared_setting
  step "Done. Goodnotes Reader $(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist") is installed, restart your AI tools."
  exit 0
fi

parse_arguments "$@"
install_app
grant_access
apply_shared_setting
(( $# )) || choose_targets "Register Goodnotes Reader with which AI tools?"

if (( ${#selected} )); then
  step "Registering the \"$NAME\" MCP server"
  run_for_selected register
else
  print "No AI tool selected. Add this MCP server manually: $SERVER mcp"
fi

step "Done. Restart your AI tools and ask about your Goodnotes notes."
if ! has claude && [[ -d /Applications/Claude.app ]]; then
  print "Claude Code in the Claude app: run /plugin marketplace add $ROOT, then /plugin install $PLUGIN"
fi
