#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root_dir"

require_clean_tree() {
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "error: working tree is dirty; commit/stash first" >&2
    exit 1
  fi
}

sync_one() {
  local name="$1"
  local prefix="$2"
  local remote="$3"
  local ref="$4"

  echo "==> $name ($ref)"

  # Ensure we have a stable remote name for subtree operations.
  if git remote get-url "$name" >/dev/null 2>&1; then
    git remote set-url "$name" "$remote" >/dev/null
  else
    git remote add "$name" "$remote" >/dev/null
  fi

  # Fetch can be noisy on first run (many tags); silence it.
  git fetch --tags --quiet "$name" >/dev/null 2>&1

  if [[ -d "$prefix" ]]; then
    git subtree pull --prefix="$prefix" "$name" "$ref" --squash
  else
    git subtree add --prefix="$prefix" "$name" "$ref" --squash
  fi
}

usage() {
  cat <<'EOF'
Usage:
  scripts/sync-subtrees.sh [--autostash] [--no-clean-check]

Updates vendored dependencies in deps/ using git subtree.
EOF
}

check_clean=1
autostash=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --autostash) autostash=1; shift ;;
    --no-clean-check) check_clean=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown arg: $1" >&2; usage; exit 2 ;;
  esac
done

stashed=0
stash_before=""
if [[ "$autostash" == "1" ]]; then
  stash_before="$(git rev-parse -q --verify refs/stash 2>/dev/null || true)"
  git stash push -u -m "sync-subtrees autostash" >/dev/null 2>&1 || true
  stash_after="$(git rev-parse -q --verify refs/stash 2>/dev/null || true)"
  if [[ "$stash_after" != "$stash_before" ]]; then
    stashed=1
    trap 'git stash pop >/dev/null' EXIT
  fi
fi

if [[ "$check_clean" == "1" ]]; then
  require_clean_tree
fi

mkdir -p deps

sync_one "limine" "deps/limine" "https://codeberg.org/Limine/Limine.git" "v10.x-binary"
sync_one "limine-protocol" "deps/limine-protocol" "https://codeberg.org/Limine/limine-protocol.git" "trunk"

echo "done"
