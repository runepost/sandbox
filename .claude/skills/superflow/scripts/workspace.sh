#!/usr/bin/env bash
# Manage the per-workdir task link {main root}/superflow/{project}/{workdir-name} -> ../../.ai/tasks/{task-id}
# {project} = folder name of the main root. Open superflow/{project}/ as the Obsidian vault: the vault is
# named after the folder, so every project gets its own name. The links live outside .ai/ on purpose:
# Obsidian does not follow symlinks that point inside the same vault.
# Usage: workspace.sh name | ensure-ignore | link <task-id> | unlink | current
set -euo pipefail
ROOT="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
TOP="$(git rev-parse --show-toplevel)"
PROJECT="$(basename "$ROOT")"
BASE="$ROOT/superflow"
LINKS="$BASE/$PROJECT"

workdir_name() {
  if [ "$TOP" = "$ROOT" ]; then echo main; return; fi
  case "$TOP" in
    */.ai/worktrees/*) echo "$TOP" | sed -E 's#.*/\.ai/worktrees/([^/]+).*#\1#';;
    *) basename "$TOP" | tr 'A-Z' 'a-z' | sed -E 's/[^a-z0-9]+/-/g;s/^-+|-+$//g';;
  esac
}
NAME="$(workdir_name)"

ensure_ignore() {
  local ex; ex="$(git rev-parse --path-format=absolute --git-path info/exclude)"   # shared by all worktrees
  mkdir -p "$(dirname "$ex")"; touch "$ex"
  for p in "/.ai/" "/superflow/"; do
    if ! grep -qxF "$p" "$ex" && ! git -C "$ROOT" check-ignore -q -- "${p#/}" 2>/dev/null; then
      echo "$p" >> "$ex"; echo "ignored: $p (added to $ex)"
    fi
  done
}

migrate_flat() {   # previous layout: superflow/{workdir} directly in superflow/
  local l
  for l in "$BASE"/*; do
    [ -L "$l" ] || continue
    mkdir -p "$LINKS"
    ln -sfn "../../.ai/tasks/$(basename "$(readlink "$l")")" "$LINKS/$(basename "$l")"; rm "$l"
    echo "migrated link $(basename "$l") -> superflow/$PROJECT/"
  done
}

migrate_legacy() {   # old layout: .ai/workspace (symlink, or dir of symlinks)
  local old="$ROOT/.ai/workspace"
  if [ -L "$old" ]; then
    local tgt; tgt="$(basename "$(readlink "$old")")"; rm "$old"
    mkdir -p "$LINKS"; ln -sfn "../../.ai/tasks/$tgt" "$LINKS/main"; echo "migrated legacy single link -> superflow/main ($tgt)"
  elif [ -d "$old" ]; then
    mkdir -p "$LINKS"
    for l in "$old"/*; do
      [ -L "$l" ] || continue
      ln -sfn "../../.ai/tasks/$(basename "$(readlink "$l")")" "$LINKS/$(basename "$l")"; rm "$l"
      echo "migrated legacy link $(basename "$l")"
    done
    rmdir "$old" 2>/dev/null || echo "WARN: $old still has other content; left in place, ask the user"
  fi
}

case "${1:-}" in
  name) echo "$NAME";;
  ensure-ignore) mkdir -p "$ROOT/.ai" "$LINKS"; ensure_ignore; migrate_flat;;
  link)
    id="${2:?task-id required}"
    [ -d "$ROOT/.ai/tasks/$id" ] || { echo "no such task folder: .ai/tasks/$id" >&2; exit 1; }
    mkdir -p "$LINKS"; ensure_ignore; migrate_legacy; migrate_flat
    ln -sfn "../../.ai/tasks/$id" "$LINKS/$NAME"
    echo "$LINKS/$NAME -> $(readlink "$LINKS/$NAME")";;
  unlink) [ -L "$LINKS/$NAME" ] && rm "$LINKS/$NAME" && echo "removed superflow/$PROJECT/$NAME" || echo "no link for $NAME";;
  current) [ -L "$LINKS/$NAME" ] && basename "$(readlink "$LINKS/$NAME")" || true;;
  *) echo "usage: workspace.sh name|ensure-ignore|link <task-id>|unlink|current" >&2; exit 2;;
esac
