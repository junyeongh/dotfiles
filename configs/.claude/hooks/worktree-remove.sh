#!/usr/bin/env bash
set -euo pipefail

dir=$(jq -r .worktree_path)
[[ -d $dir ]] || exit 0
root=$(dirname "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)")
git -C "$root" worktree remove --force "$dir" >&2
