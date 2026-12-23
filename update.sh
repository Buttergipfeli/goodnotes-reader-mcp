#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}
source "$ROOT/lib/common.zsh"

releases() { git -C "$ROOT" tag --list 'v*' --sort=-v:refname }

case ${1:-} in
  -h|--help)
    git -C "$ROOT" fetch --tags --quiet origin 2>/dev/null || true
    print "Usage: update.sh [VERSION]"
    print
    print "Updates Goodnotes Reader to the latest release, or to VERSION (e.g. v0.3.0) to pin"
    print "that release. Fetches the release from GitHub with git and rebuilds the app. Your"
    print "AI tool settings stay as they are."
    print
    print "Releases:"
    releases | sed 's/^/  /'
    exit 0 ;;
esac

git -C "$ROOT" fetch --tags --quiet origin
target=${1:-$(releases | head -1)}
if [[ -z $target ]]; then
  print "No release has been published yet, nothing to update."
  exit 0
fi
[[ $target == v* ]] || target=v$target
if [[ $target != v<->.<->.<-> ]] || ! git -C "$ROOT" rev-parse --verify --quiet "refs/tags/$target" >/dev/null; then
  print -r -- "Unknown release: $target. See update.sh --help."
  exit 64
fi

current=$(git -C "$ROOT" describe --tags --exact-match 2>/dev/null || git -C "$ROOT" rev-parse --short HEAD)
if (( ! $# )) && git -C "$ROOT" merge-base --is-ancestor "refs/tags/$target" HEAD; then
  step "Already up to date ($current includes the latest release $target)."
  exit 0
fi

step "Updating Goodnotes Reader from $current to $target"
git -C "$ROOT" checkout --quiet --detach "refs/tags/$target"
exec "$ROOT/install.sh" --app-only
