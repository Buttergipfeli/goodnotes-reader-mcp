#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

TARGETS=($TOOLS app)
LABEL[app]="Goodnotes Reader"
FAILURE="not registered or could not be removed, check"
typeset -A CHANGES=(
  claude "app: ${CONFIG[claude]/#$HOME/~}, terminal: claude plugin uninstall $PLUGIN"
  codex "codex mcp remove (~/.codex/config.toml)"
  gemini "gemini mcp remove -s user (~/.gemini/settings.json)"
  antigravity "${CONFIG[antigravity]/#$HOME/~}"
  opencode "${${CONFIG[opencode]:h}/#$HOME/~}"
  vscode "${CONFIG[vscode]/#$HOME/~}"
  cursor "${CONFIG[cursor]/#$HOME/~}"
  windsurf "${CONFIG[windsurf]/#$HOME/~}"
  devin "${CONFIG[devin]/#$HOME/~}"
  app "stops it, forgets the folder access and settings, deletes ~/Applications/GoodnotesReader.app"
)

usage() {
  print "Usage: uninstall.sh [all | TARGET...]"
  print
  print "Removes the \"$NAME\" MCP server from the chosen AI tools and, with \"app\", deletes"
  print "Goodnotes Reader itself. Without arguments you pick from a numbered list. \"all\""
  print "selects every tool found on this Mac and the app. Edited JSON files keep a"
  print ".goodnotes-reader-mcp.bak copy."
  print "\"all\" also deletes the folder of the ready-made app. A git clone stays, delete it yourself."
  print "Nothing else is touched, your Goodnotes notes stay as they are."
  print
  print_targets
}

unregister() {
  case $1 in
    claude)
      local failed=0
      if has claude; then
        claude plugin uninstall "$PLUGIN" || failed=1
        claude plugin marketplace remove "$NAME" || true
      fi
      edit_json remove "$CONFIG[claude]" mcpServers && return $failed ;;
    codex) "$(cli codex)" mcp remove "$NAME" ;;
    gemini) gemini mcp remove -s user "$NAME" ;;
    opencode)
      for file in "$CONFIG[opencode]" "${CONFIG[opencode]%c}"; do
        edit_json remove "$file" mcp && edit_json remove "$file" mcp.servers || return
      done ;;
    vscode) edit_json remove "$CONFIG[vscode]" servers ;;
    app)
      [[ -x $SERVER ]] && "$SERVER" revoke
      rm -rf "$APP"
      pkill -x GoodnotesReader || true ;;
    *) edit_json remove "$CONFIG[$1]" mcpServers ;;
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
detected_targets
remaining=(${detected:|selected})
if (( ${#remaining} )) || [[ -e $APP ]]; then
  exit 0
elif [[ -e $ROOT/.git ]]; then
  print "You can delete ${ROOT/#$HOME/~} now."
elif [[ -x $ROOT/bin/GoodnotesReader ]]; then
  for item in $PACKAGE; do rm -rf "$ROOT/$item"; done
  if rmdir "$ROOT" 2>/dev/null; then
    print "The folder ${ROOT/#$HOME/~} was removed as well."
  else
    print "Your own files in ${ROOT/#$HOME/~} were kept."
  fi
fi
