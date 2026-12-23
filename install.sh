#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

MINIMUM_MACOS=26
TESTED_MACOS=27
BUILD_DIR=${BUILD_DIR:-$ROOT/.build}
CODESIGN_IDENTITY=${CODESIGN_IDENTITY:--}
TARGETS=($TOOLS)
FAILURE="add manually: $SERVER mcp"
typeset -A CHANGES=(
  claude "app: ${CONFIG[claude]/#$HOME/~}, terminal: claude plugin install $PLUGIN"
  codex "codex mcp add (~/.codex/config.toml)"
  gemini "gemini mcp add -s user (~/.gemini/settings.json)"
  antigravity "${CONFIG[antigravity]/#$HOME/~}"
  opencode "opencode mcp add (${${CONFIG[opencode]:h}/#$HOME/~})"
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
  print -- "--app-only installs only the app and leaves the AI tools as they are."
  print -- "--exclude-shared hides notebooks shared with or by you from AI tools, --include-shared"
  print "shows them again (the default). Shared notebooks can contain text by other people."
  print "Edited JSON files keep a .goodnotes-reader-mcp.bak copy. Undo everything with uninstall.sh."
  print
  print_targets
}

register() {
  case $1 in
    claude)
      if has claude; then
        claude plugin marketplace remove "$NAME" || true
        claude plugin marketplace add "$ROOT" && claude plugin install "$PLUGIN" || return
      fi
      [[ ! -d $CLAUDE_APP ]] || edit_json add "$CONFIG[claude]" mcpServers ;;
    codex) "$(cli codex)" mcp add "$NAME" -- "$SERVER" mcp ;;
    gemini)
      gemini mcp remove -s user "$NAME" >/dev/null 2>&1 || true
      gemini mcp add -s user "$NAME" "$SERVER" mcp ;;
    opencode)
      local opencode="$(cli opencode)" flags=()
      "$opencode" mcp add --help 2>&1 | grep -q -- --global && flags=(--global)
      (cd "$HOME" && "$opencode" mcp add $flags "$NAME" -- "$SERVER" mcp) ;;
    vscode) "$(cli code)" --add-mcp "$(jq -nc --arg name "$NAME" --arg server "$SERVER" '{name: $name, type: "stdio", command: $server, args: ["mcp"]}')" ;;
    cursor) edit_json add "$CONFIG[cursor]" mcpServers stdio ;;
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
  local binary=$ROOT/bin/GoodnotesReader
  check_system
  if [[ -x $binary ]]; then
    step "Installing Goodnotes Reader"
  else
    require_build_tools
    step "Building Goodnotes Reader"
    swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_DIR"
    binary=$BUILD_DIR/release/GoodnotesReader
  fi
  local stage=${APP:h}/.goodnotes-reader-mcp.new
  local new=$stage/${APP:t}
  rm -rf "$stage"
  mkdir -p "$new/Contents/MacOS"
  cp "$binary" "$new/Contents/MacOS/"
  cp "$ROOT/Resources/Info.plist" "$new/Contents/"
  plutil -replace GoodnotesReaderSource -string "$ROOT" "$new/Contents/Info.plist"
  codesign --force --options runtime --sign "$CODESIGN_IDENTITY" \
    --entitlements "$ROOT/Resources/GoodnotesReader.entitlements" "$new"
  [[ ! -e $APP ]] || mv "$APP" "$stage/old"
  mv "$new" "$APP"
  rm -rf "$stage"
}

grant_access() {
  "$SERVER" access >/dev/null 2>&1 && return
  step "Click \"Grant Read Access\" in the dialog"
  open -W "$APP" || true
  case $("$SERVER" access || true) in
    full) ;;
    text-only) print "Text search works, page images need access to the whole Goodnotes folder. Run install.sh again to grant it." ;;
    *)
      print "No access to the Goodnotes folder yet, so the installation is not finished."
      print "If macOS blocked the app: open System Settings > Privacy & Security, scroll down and"
      print "click \"Open Anyway\". Then continue with: $ROOT/install.sh"
      exit 1 ;;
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
