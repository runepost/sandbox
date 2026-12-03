#!/usr/bin/env bash
# Locations and housekeeping for the superflow vault folder.
#
# The vault folder {main root}/superflow is the project's folder in the user's Obsidian vault
# (mounted from the host; git-ignored via .git/info/exclude). Layout:
#   superflow/task-{id}.md            task file (frontmatter + links to the phase files), used by Bases
#   superflow/tasks/task-{id}/        phase files 02-SPEC.md … 07-PR.md, attachments/
#   superflow/archive/                finished tasks (task-{id}.md and task-{id}/)
#
# Usage: workspace.sh name | root | vault | ensure | archive <id> | migrate
#   name     workdir name (main, or the worktree label)
#   root     main root of the repository
#   vault    path of the vault folder
#   ensure   create tasks/ and archive/ and git-ignore the vault (and .ai/)
#   archive  move a task (file + folder) to archive/
#   migrate  move tasks of the old layout (.ai/tasks/{id}/01-TASK.md, superflow/{project}/ links) into the vault
set -euo pipefail
ROOT="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
TOP="$(git rev-parse --show-toplevel)"
VAULT="$ROOT/superflow"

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
  for p in "/superflow/" "/.ai/"; do
    if ! grep -qxF "$p" "$ex" && ! git -C "$ROOT" check-ignore -q -- "${p#/}" 2>/dev/null; then
      echo "$p" >> "$ex"; echo "ignored: $p (added to $ex)"
    fi
  done
}

ensure() { ensure_ignore; mkdir -p "$VAULT/tasks" "$VAULT/archive"; }

migrate() {
  ensure
  local d id n=0
  for d in "$ROOT"/.ai/tasks/*/; do
    [ -d "$d" ] || continue
    id="$(basename "$d")"
    if [ -e "$VAULT/tasks/task-$id" ] || [ -e "$VAULT/task-$id.md" ]; then echo "WARN: task-$id already in the vault, left $d in place"; continue; fi
    mv "$d" "$VAULT/tasks/task-$id"
    if [ -f "$VAULT/tasks/task-$id/01-TASK.md" ]; then
      mv "$VAULT/tasks/task-$id/01-TASK.md" "$VAULT/task-$id.md"
    fi
    echo "migrated $id (task file needs a Files section and project field, see SKILL.md)"; n=$((n+1))
  done
  # old symlinks are obsolete
  rm -rf "$ROOT/.ai/workspace" 2>/dev/null || true
  [ -d "$VAULT/$(basename "$ROOT")" ] && find "$VAULT/$(basename "$ROOT")" -maxdepth 1 -type l -delete 2>/dev/null \
    && rmdir "$VAULT/$(basename "$ROOT")" 2>/dev/null || true
  rmdir "$ROOT/.ai/tasks" 2>/dev/null || true
  echo "migrated $n task(s)"
}

archive() {
  local id="${1:?task-id required}"
  [ -d "$VAULT/tasks/task-$id" ] || [ -f "$VAULT/task-$id.md" ] || { echo "no such task: $id" >&2; exit 1; }
  mkdir -p "$VAULT/archive"
  [ -d "$VAULT/tasks/task-$id" ] && mv "$VAULT/tasks/task-$id" "$VAULT/archive/task-$id"
  if [ -f "$VAULT/task-$id.md" ]; then
    mv "$VAULT/task-$id.md" "$VAULT/archive/task-$id.md"
    sed -i.bak "s#](tasks/task-$id/#](task-$id/#g" "$VAULT/archive/task-$id.md" && rm -f "$VAULT/archive/task-$id.md.bak"   # links now sit next to the folder
  fi
  echo "archived task-$id"
}

case "${1:-}" in
  name) echo "$NAME";;
  root) echo "$ROOT";;
  vault) echo "$VAULT";;
  ensure) ensure;;
  archive) archive "${2:-}";;
  migrate) migrate;;
  *) echo "usage: workspace.sh name|root|vault|ensure|archive <task-id>|migrate" >&2; exit 2;;
esac
