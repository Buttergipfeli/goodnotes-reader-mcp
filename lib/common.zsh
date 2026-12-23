APP="$HOME/Applications/GoodnotesReader.app"
SERVER="$APP/Contents/MacOS/GoodnotesReader"
NAME=goodnotes
MARKETPLACE=Buttergipfeli/goodnotes-reader
PLUGIN=goodnotes-reader@goodnotes-reader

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
typeset -A CONFIG=(
  claude-desktop "$HOME/Library/Application Support/Claude/claude_desktop_config.json"
  antigravity "$HOME/.gemini/config/mcp_config.json"
  opencode "$HOME/.config/opencode/opencode.jsonc"
  vscode "$HOME/Library/Application Support/Code/User/mcp.json"
  cursor "$HOME/.cursor/mcp.json"
  windsurf "$HOME/.codeium/windsurf/mcp_config.json"
  devin "$HOME/.config/devin/mcp_config.json"
)

EDIT_JSON='
import json, os, shutil, sys
action, path, root, name = sys.argv[1:5]
exists = os.path.exists(path) and os.path.getsize(path) > 0
data = {}
if exists:
    with open(path) as f:
        data = json.load(f)
if action == "remove":
    if name not in data.get(root, {}):
        sys.exit(0)
    del data[root][name]
else:
    data.setdefault(root, {})[name] = json.loads(sys.argv[5])
if exists:
    shutil.copyfile(path, path + ".goodnotes-reader.bak")
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
'

step() { print -P "%B==> $1%b" }
has() { command -v "$1" >/dev/null 2>&1 }
edit_json() { /usr/bin/python3 -I -c "$EDIT_JSON" "$@" }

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
    app) [[ -d $APP ]] ;;
  esac
}

print_targets() {
  print "Targets:"
  for target in $TARGETS; do
    printf "  %-15s %-18s %s\n" $target $LABEL[$target] $CHANGES[$target]
  done
}

detected_targets() {
  detected=()
  for target in $TARGETS; do
    is_installed $target && detected+=($target)
  done
  return 0
}

parse_arguments() {
  selected=()
  for argument in "$@"; do
    case $argument in
      -h|--help) usage; exit 0 ;;
      all) detected_targets; selected+=($detected) ;;
      *)
        if (( ! ${TARGETS[(Ie)$argument]} )); then
          print "Unknown target: $argument\n"
          usage
          exit 64
        fi
        selected+=($argument) ;;
    esac
  done
  if (( $# == 0 )) && [[ ! -t 0 ]]; then
    print "Nothing given. Run ${ZSH_ARGZERO:t} all or ${ZSH_ARGZERO:t} TARGET..., see ${ZSH_ARGZERO:t} --help."
    exit 64
  fi
}

choose_targets() {
  detected_targets
  (( ${#detected} )) || return 0
  step "$1"
  print "  1) All of the below"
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

run_for_selected() {
  local action=$1
  for target in ${(u)selected}; do
    if $action $target >/dev/null 2>&1; then
      print "    ✓ $LABEL[$target]  ($CHANGES[$target])"
    else
      print "    ✗ $LABEL[$target]: $FAILURE ($CHANGES[$target])"
    fi
  done
}
