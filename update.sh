#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

if [[ -e $ROOT/.git ]]; then
  require_build_tools
  releases() {
    git -C "$ROOT" fetch --tags --quiet origin
    git -C "$ROOT" tag --list 'v*' --sort=-v:refname
  }
  includes() { git -C "$ROOT" merge-base --is-ancestor "refs/tags/$1" HEAD }
  switch_to() {
    git -C "$ROOT" checkout --quiet --detach "refs/tags/$1"
    exec "$ROOT/install.sh" --app-only
  }
  current=$(git -C "$ROOT" describe --tags --exact-match 2>/dev/null || git -C "$ROOT" rev-parse --short HEAD)
else
  releases() {
    curl -fsSL "https://api.github.com/repos/$REPOSITORY/releases?per_page=100" \
      | jq -r '.[] | select(any(.assets[]; .name == "goodnotes-reader-mcp.tar.gz")) | .tag_name' | sort -rV
  }
  includes() { [[ $1 == $current ]] }
  switch_to() { GOODNOTES_READER_FOLDER=$ROOT GOODNOTES_READER_VERSION=$1 exec "$ROOT/get.sh" --app-only }
  current=v$(jq -r .version "$ROOT/plugin/.claude-plugin/plugin.json")
fi

case ${1:-} in
  -h|--help)
    print "Usage: update.sh [VERSION]"
    print
    print "Updates Goodnotes Reader to the latest release, or to VERSION (e.g. v0.5.0) to pin"
    print "that release. A ready-made installation downloads the new app from GitHub, a git"
    print "clone fetches the source and rebuilds it. Your AI tool settings stay as they are."
    print
    print "Installed: $current"
    print "Releases:"
    releases | sed 's/^/  /'
    exit 0 ;;
esac

available=(${(f)"$(releases)"})
if (( ! ${#available} )); then
  print "No release has been published yet, nothing to update."
  exit 0
fi
target=${1:-$available[1]}
[[ $target == v* ]] || target=v$target
if (( ! ${available[(Ie)$target]} )); then
  print -r -- "Unknown release: $target. See update.sh --help."
  exit 64
fi

if (( ! $# )) && includes "$target"; then
  step "Already up to date ($current includes the latest release $target)."
  exit 0
fi

step "Updating Goodnotes Reader from $current to $target"
switch_to "$target"
