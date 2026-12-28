#!/usr/bin/env bash
set -euo pipefail

input=$(cat)
name=$(jq -r .name <<<"$input")
cd "$(jq -r .cwd <<<"$input")"

# The common dir points at the main checkout even when called from a linked worktree.
root=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
dir="$root/.worktrees/$name"

if [[ ! -d $dir ]]; then
  if git show-ref --verify --quiet "refs/heads/$name"; then
    git worktree add "$dir" "$name" >&2
  else
    git worktree add -b "$name" "$dir" HEAD >&2
  fi
fi

echo "$dir"
