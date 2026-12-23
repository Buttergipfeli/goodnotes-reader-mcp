#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h}

case ${1:-} in
  -h|--help)
    print "Usage: update.sh [VERSION]"
    print
    print "Updates Goodnotes Reader to the latest release, or to VERSION (e.g. v0.3.0) to pin"
    print "that release. Fetches the release from GitHub with git and rebuilds the app. Your"
    print "AI tool settings stay as they are."
    print
    print "Releases:"
    git -C "$ROOT" tag --list 'v*' --sort=-v:refname | sed 's/^/  /'
    exit 0 ;;
esac

git -C "$ROOT" fetch --tags --quiet origin
target=${1:-$(git -C "$ROOT" tag --list 'v*' --sort=-v:refname | head -1)}
[[ -z $target || $target == v* ]] || target=v$target
if [[ -z $target ]] || ! git -C "$ROOT" rev-parse --verify --quiet "refs/tags/$target" >/dev/null; then
  print "Unknown release: ${target:-none}. See update.sh --help."
  exit 64
fi

current=$(git -C "$ROOT" describe --tags --exact-match 2>/dev/null || git -C "$ROOT" rev-parse --short HEAD)
print -P "%B==> Updating Goodnotes Reader from $current to $target%b"
git -C "$ROOT" checkout --quiet "$target"
exec "$ROOT/install.sh" --app-only
