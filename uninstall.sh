#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

TARGETS=($TOOLS app)
LABEL[app]="Goodnotes Reader"
FAILURE="not registered or could not be removed, check"
typeset -A CHANGES=(
  claude-code "claude plugin uninstall $PLUGIN"
  claude-desktop "${CONFIG[claude-desktop]/#$HOME/~}"
  codex "codex mcp remove (~/.codex/config.toml)"
  gemini "gemini mcp remove -s user (~/.gemini/settings.json)"
  antigravity "agy mcp remove or ${CONFIG[antigravity]/#$HOME/~}"
  opencode "${CONFIG[opencode]/#$HOME/~}"
  vscode "${CONFIG[vscode]/#$HOME/~}"
  cursor "${CONFIG[cursor]/#$HOME/~}"
  windsurf "${CONFIG[windsurf]/#$HOME/~}"
  devin "${CONFIG[devin]/#$HOME/~}"
  app "forgets the folder access, deletes ~/Applications/GoodnotesReader.app"
)

usage() {
  print "Usage: uninstall.sh [all | TARGET...]"
  print
  print "Removes the \"$NAME\" MCP server from the chosen AI tools and, with \"app\", deletes"
  print "Goodnotes Reader itself. Without arguments you pick from a numbered list. \"all\""
  print "selects every tool found on this Mac and the app. Edited JSON files keep a"
  print ".goodnotes-reader.bak copy."
  print "Nothing else is touched, your Goodnotes notes stay as they are."
  print
  print_targets
}

unregister() {
  case $1 in
    claude-code)
      claude plugin uninstall "$PLUGIN"
      claude plugin marketplace remove goodnotes-reader >/dev/null 2>&1 || true ;;
    codex) codex mcp remove "$NAME" ;;
    gemini) gemini mcp remove -s user "$NAME" ;;
    antigravity)
      if has agy; then
        agy mcp remove "$NAME"
      else
        edit_json remove "$CONFIG[antigravity]" mcpServers "$NAME"
      fi ;;
    opencode)
      edit_json remove "$CONFIG[opencode]" mcp "$NAME"
      edit_json remove "${CONFIG[opencode]%c}" mcp "$NAME" ;;
    vscode) edit_json remove "$CONFIG[vscode]" servers "$NAME" ;;
    app)
      [[ -x $SERVER ]] && "$SERVER" revoke
      rm -rf "$APP" ;;
    *) edit_json remove "$CONFIG[$1]" mcpServers "$NAME" ;;
  esac
}

parse_arguments "$@"
(( $# )) || choose_targets "Remove Goodnotes Reader from what?"

if (( ! ${#selected} )); then
  print "Nothing selected, nothing removed."
  exit 0
fi

step "Removing Goodnotes Reader"
run_for_selected unregister

step "Done. Restart the AI tools you changed."
if (( ${selected[(Ie)app]} )); then
  print "You can delete ${ROOT/#$HOME/~} now."
fi
if ! has claude && [[ -d /Applications/Claude.app ]]; then
  print "Claude Code in the Claude app: run /plugin uninstall $PLUGIN"
fi
