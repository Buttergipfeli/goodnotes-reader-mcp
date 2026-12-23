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

register_claude_code() {
  claude plugin marketplace add "$MARKETPLACE" >/dev/null 2>&1 || true
  claude plugin install "goodnotes-reader@goodnotes-reader"
}
register_codex() { codex mcp add "$NAME" -- "$SERVER" mcp }
register_gemini() {
  gemini mcp remove -s user "$NAME" >/dev/null 2>&1 || true
  gemini mcp add -s user "$NAME" "$SERVER" mcp
}
register_antigravity() {
  if has agy; then
    agy mcp add "$NAME" -- "$SERVER" mcp
  else
    merge_json "$HOME/.gemini/config/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY"
  fi
}
register_opencode() { (cd "$HOME" && opencode mcp add "$NAME" -- "$SERVER" mcp) }
register_vscode() { code --add-mcp "{\"name\":\"$NAME\",\"type\":\"stdio\",\"command\":\"$SERVER\",\"args\":[\"mcp\"]}" }
register_cursor() { merge_json "$HOME/.cursor/mcp.json" mcpServers "$NAME" "{\"type\":\"stdio\",\"command\":\"$SERVER\",\"args\":[\"mcp\"]}" }
register_devin() { merge_json "$HOME/.config/devin/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY" }
register_windsurf() { merge_json "$HOME/.codeium/windsurf/mcp_config.json" mcpServers "$NAME" "$STDIO_ENTRY" }
register_claude_desktop() { merge_json "$HOME/Library/Application Support/Claude/claude_desktop_config.json" mcpServers "$NAME" "$STDIO_ENTRY" }

detect_tools() {
  tools=()
  has claude && tools+=("claude_code|Claude Code|claude plugin install")
  has codex && tools+=("codex|Codex|codex mcp add")
  has gemini && tools+=("gemini|Gemini CLI|gemini mcp add")
  if has agy; then
    tools+=("antigravity|Antigravity|agy mcp add")
  elif [[ -d /Applications/Antigravity.app || -d $HOME/.gemini/antigravity ]]; then
    tools+=("antigravity|Antigravity|~/.gemini/config/mcp_config.json")
  fi
  has opencode && tools+=("opencode|OpenCode|opencode mcp add")
  has code && tools+=("vscode|VS Code (Copilot)|code --add-mcp")
  [[ -d $HOME/.cursor || -d /Applications/Cursor.app ]] && tools+=("cursor|Cursor|~/.cursor/mcp.json")
  [[ -d $HOME/.config/devin ]] && tools+=("devin|Devin Desktop|~/.config/devin/mcp_config.json")
  [[ -d $HOME/.codeium/windsurf ]] && tools+=("windsurf|Windsurf|~/.codeium/windsurf/mcp_config.json")
  [[ -d /Applications/Claude.app ]] && tools+=("claude_desktop|Claude Desktop|~/Library/Application Support/Claude/claude_desktop_config.json")
  return 0
}

register_tools() {
  detect_tools
  if (( ${#tools} == 0 )); then
    print "No supported AI tool found. Add this MCP server manually: $SERVER mcp"
    return
  fi

  step "Registering the \"$NAME\" MCP server with:"
  for tool in $tools; do
    print "    ${${tool#*|}%%|*}  (${tool##*|})"
  done
  if [[ -t 0 ]]; then
    read -r "answer?Continue? [Y/n] "
    [[ $answer == [nN]* ]] && return
  fi

  for tool in $tools; do
    local id=${tool%%|*} label=${${tool#*|}%%|*}
    if "register_$id" >/dev/null 2>&1; then
      print "    ✓ $label"
    else
      print "    ✗ $label: add manually: $SERVER mcp"
    fi
  done
}

install_app
grant_access
register_tools

step "Done. Restart your AI tools and ask about your Goodnotes notes."
if ! has claude && [[ -d /Applications/Claude.app ]]; then
  print "Claude Code in the Claude app: run /plugin marketplace add $MARKETPLACE, then /plugin install goodnotes-reader@goodnotes-reader"
fi
