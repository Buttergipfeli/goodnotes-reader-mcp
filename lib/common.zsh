APP="$HOME/Applications/GoodnotesReader.app"
SERVER="$APP/Contents/MacOS/GoodnotesReader"
NAME=goodnotes-reader-mcp
REPOSITORY=Buttergipfeli/goodnotes-reader-mcp
PACKAGE=(bin lib get.sh install.sh update.sh uninstall.sh plugin .claude-plugin Resources LICENSE README.md)
PLUGIN=goodnotes-reader-mcp@goodnotes-reader-mcp

CLAUDE_APP=/Applications/Claude.app

TOOLS=(claude codex gemini antigravity opencode vscode cursor windsurf devin)
typeset -A LABEL=(
  claude "Claude"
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
  claude "$HOME/Library/Application Support/Claude/claude_desktop_config.json"
  antigravity "$HOME/.gemini/config/mcp_config.json"
  opencode "$HOME/.config/opencode/opencode.jsonc"
  vscode "$HOME/Library/Application Support/Code/User/mcp.json"
  cursor "$HOME/.cursor/mcp.json"
  windsurf "$HOME/.codeium/windsurf/mcp_config.json"
  devin "$HOME/.config/devin/mcp_config.json"
)
typeset -A BUNDLED_CLI=(
  codex "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
  opencode "/Applications/OpenCode.app/Contents/Resources/opencode-cli"
  code "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
)

EDIT_JSON='
  ($root | split(".")) as $path | getpath($path + [$name]) as $current
  | if $current != null and ([$current.command] | flatten | index($server) | not) then error("belongs to another program")
    elif $action == "remove" then delpaths([$path + [$name]])
    else setpath($path + [$name]; (if $type == "" then {} else {type: $type} end) + {command: $server, args: ["mcp"]}) end
'

step() { print -P "%B==> ${1//\%/%%}%b" }
cli() { whence -p "$1" || { [[ -x ${BUNDLED_CLI[$1]:-} ]] && print -r -- "$BUNDLED_CLI[$1]" } }
has() { cli "$1" >/dev/null }
require_build_tools() {
  local tools=$(xcode-select -p 2>/dev/null)
  [[ -z $tools || ! -d $tools ]] || return 0
  print "This is the source version, it needs the Xcode Command Line Tools to build the app."
  print "Install them with: xcode-select --install"
  print "Or use the ready-made app, which works without them: https://github.com/$REPOSITORY#quick-start"
  exit 1
}
edit_json() {
  local action=$1 file=$2 root=$3 type=${4:-} target=${2:A} old='{}' new
  [[ ! -s $file ]] || old=$(<$file)
  old=$(print -r -- "$old" | jq .) || return
  new=$(print -r -- "$old" | jq --arg action "$action" --arg root "$root" --arg name "$NAME" --arg server "$SERVER" --arg type "$type" "$EDIT_JSON") || return
  [[ $new != $old ]] || return 0
  mkdir -p "${target:h}" || return
  if [[ -s $file ]]; then
    cp -p "$file" "$file.$NAME.bak" && cp -p "$target" "$target.$NAME.new" || return
  fi
  print -r -- "$new" > "$target.$NAME.new" && mv -f "$target.$NAME.new" "$target"
}

is_installed() {
  case $1 in
    claude) has claude || [[ -d $CLAUDE_APP ]] ;;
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
