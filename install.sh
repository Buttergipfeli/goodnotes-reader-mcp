#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
BUILD_DIR=${BUILD_DIR:-$ROOT/.build}
CODESIGN_IDENTITY=${CODESIGN_IDENTITY:--}
APP="$HOME/Applications/GoodnotesReader.app"
SERVER="$APP/Contents/MacOS/GoodnotesReader"
NAME=goodnotes
MARKETPLACE=Buttergipfeli/goodnotes-reader
STDIO_ENTRY="{\"command\":\"$SERVER\",\"args\":[\"mcp\"]}"

TOOLS=(claude-code claude-desktop codex gemini antigravity opencode vscode cursor windsurf devin)
typeset -A LABEL=(
  claude-code "Claude Code"
  claude-desktop "Claude Desktop"
  codex "Codex"
  gemini "Gemini CLI"
  antigravity "Antigravity"
  opencode "OpenCode"
  vscode "VS Code (Copilot)"
  cursor "Cursor"
  windsurf "Windsurf"
  devin "Devin Desktop"
)
typeset -A CHANGES=(
  claude-code "claude plugin install goodnotes-reader"
  claude-desktop "~/Library/Application Support/Claude/claude_desktop_config.json"
  codex "codex mcp add (~/.codex/config.toml)"
  gemini "gemini mcp add -s user (~/.gemini/settings.json)"
  antigravity "agy mcp add or ~/.gemini/config/mcp_config.json"
  opencode "opencode mcp add (~/.config/opencode/opencode.jsonc)"
  vscode "code --add-mcp (VS Code user profile)"
  cursor "~/.cursor/mcp.json"
  windsurf "~/.codeium/windsurf/mcp_config.json"
  devin "~/.config/devin/mcp_config.json"
)

MERGE_JSON='
import json, os, shutil, sys
path, root, name, entry = sys.argv[1], sys.argv[2], sys.argv[3], json.loads(sys.argv[4])
data = {}
if os.path.exists(path) and os.path.getsize(path):
    with open(path) as f:
        data = json.load(f)
    shutil.copyfile(path, path + ".bak")
data.setdefault(root, {})[name] = entry
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
'

step() { print -P "%B==> $1%b" }
has() { command -v "$1" >/dev/null 2>&1 }
merge_json() { /usr/bin/python3 -I -c "$MERGE_JSON" "$@" }

usage() {
  print "Usage: install.sh [all | TOOL...]"
  print
  print "Installs Goodnotes Reader to ~/Applications, asks for read access to the Goodnotes"
  print "folder and registers its MCP server with the chosen AI tools. Without arguments you"
  print "pick the tools from a numbered list. \"all\" selects every tool found on this Mac."
  print
  print "Tools:"
  for tool in $TOOLS; do
    printf "  %-15s %-18s %s\n" $tool $LABEL[$tool] $CHANGES[$tool]
  done
}

is_installed() {
  case $1 in
    claude-code) has claude ;;
    claude-desktop) [[ -d /Applications/Claude.app ]] ;;
    codex) has codex ;;
    gemini) has gemini ;;
    antigravity) has agy || [[ -d /Applications/Antigravity.app || -d $HOME/.gemini/antigravity ]] ;;
    opencode) has opencode ;;
    vscode) has code ;;
    cursor) [[ -d $HOME/.cursor || -d /Applications/Cursor.app ]] ;;
    windsurf) [[ -d $HOME/.codeium/windsurf ]] ;;
    devin) [[ -d $HOME/.config/devin ]] ;;
  esac
}

register() {
  case $1 in
    claude-code)
      claude plugin marketplace add "$MARKETPLACE" >/dev/null 2>&1 || true
      claude plugin install "goodnotes-reader@goodnotes-reader" ;;
    claude-desktop) merge_json "$HOME/Library/Application Support/Claude/claude_desktop_config.json" mcpServers "$NAME" "$STDIO_ENTRY" ;;
    codex) codex mcp add "$NAME" -- "$SERVER" mcp ;;
    gemini)
      gemini mcp remove -s user "$NAME" >/dev/null 2>&1 || true
      gemini mcp add -s user "$NAME" "$SERVER" mcp ;;
    antigravity)
      if has agy; then
        agy mcp add "$NAME" -- "$SERVER" mcp
      else
        merge_json "$HOME/.gemini/config/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY"
      fi ;;
    opencode) (cd "$HOME" && opencode mcp add "$NAME" -- "$SERVER" mcp) ;;
    vscode) code --add-mcp "{\"name\":\"$NAME\",\"type\":\"stdio\",\"command\":\"$SERVER\",\"args\":[\"mcp\"]}" ;;
    cursor) merge_json "$HOME/.cursor/mcp.json" mcpServers "$NAME" "{\"type\":\"stdio\",\"command\":\"$SERVER\",\"args\":[\"mcp\"]}" ;;
    windsurf) merge_json "$HOME/.codeium/windsurf/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY" ;;
    devin) merge_json "$HOME/.config/devin/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY" ;;
  esac
}

detected_tools() {
  detected=()
  for tool in $TOOLS; do
    is_installed $tool && detected+=($tool)
  done
  return 0
}

parse_arguments() {
  selected=()
  for argument in "$@"; do
    case $argument in
      -h|--help) usage; exit 0 ;;
      all) detected_tools; selected+=($detected) ;;
      *)
        if (( ! ${TOOLS[(Ie)$argument]} )); then
          print "Unknown tool: $argument\n"
          usage
          exit 64
        fi
        selected+=($argument) ;;
    esac
  done
  if (( $# == 0 )) && [[ ! -t 0 ]]; then
    print "No tools given. Run install.sh all or install.sh TOOL..., see install.sh --help."
    exit 64
  fi
}

choose_tools() {
  detected_tools
  (( ${#detected} )) || return 0
  step "Register Goodnotes Reader with which AI tools?"
  print "  1) All detected tools"
  for index in {1..${#detected}}; do
    print "  $((index + 1))) $LABEL[$detected[index]]"
  done
  while true; do
    read -r "answer?Enter one or more numbers, e.g. 1 or 2 4: "
    selected=()
    local valid=1
    for number in ${=answer//,/ }; do
      if [[ $number == 1 ]]; then
        selected+=($detected)
      elif [[ $number == <2-> ]] && (( number <= ${#detected} + 1 )); then
        selected+=(${detected[$((number - 1))]})
      else
        valid=0
      fi
    done
    (( valid && ${#selected} )) && return 0
    print "Please enter numbers from the list."
  done
}

install_app() {
  step "Building Goodnotes Reader"
  swift build -c release --package-path "$ROOT" --scratch-path "$BUILD_DIR"
  mkdir -p "$APP/Contents/MacOS"
  cp "$BUILD_DIR/release/GoodnotesReader" "$SERVER"
  cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
  codesign --force --options runtime --sign "$CODESIGN_IDENTITY" \
    --entitlements "$ROOT/Resources/GoodnotesReader.entitlements" "$APP"
}

grant_access() {
  "$SERVER" folders >/dev/null 2>&1 && return
  step "Click \"Grant Read Access\" in the dialog"
  open -W "$APP"
  "$SERVER" folders >/dev/null 2>&1 || { print "No access to the Goodnotes folder. Run install.sh again."; exit 1 }
}

register_selected() {
  if (( ! ${#selected} )); then
    print "No AI tool selected. Add this MCP server manually: $SERVER mcp"
    return
  fi
  step "Registering the \"$NAME\" MCP server"
  for tool in ${(u)selected}; do
    if register $tool >/dev/null 2>&1; then
      print "    ✓ $LABEL[$tool]  ($CHANGES[$tool])"
    else
      print "    ✗ $LABEL[$tool]: add manually: $SERVER mcp"
    fi
  done
}

parse_arguments "$@"
install_app
grant_access
(( $# )) || choose_tools
register_selected

step "Done. Restart your AI tools and ask about your Goodnotes notes."
if ! has claude && [[ -d /Applications/Claude.app ]]; then
  print "Claude Code in the Claude app: run /plugin marketplace add $MARKETPLACE, then /plugin install goodnotes-reader@goodnotes-reader"
fi
