#!/usr/bin/env bash
# Compact overview of superflow tasks, reading only frontmatter and block markers.
# Usage: open-tasks.sh [main-root]   (default: derived from git)
#        open-tasks.sh --next-autonomous-task [--exclude id,id] [main-root]
# --next-autonomous-task prints ONE JSON object for the task an autonomous agent should work on
# now (nothing when there is none; exit code 1). It considers COMMENTS and READY tasks only,
# never the PR step (always needs the user) and never tasks active in another workdir. "Highest"
# = furthest in the workflow (review > test > code > plan > spec > task); on a tie COMMENTS before
# READY, then the lowest task id. Fields: task_id, step (the phase to run), class, status,
# reason, branch, title, workdir. The agent runs: /superflow {task_id} {step}
# Output (tab-separated): CLASS  task-id  status  next  reason  branch  title
# CLASS: READY (can be advanced now) | COMMENTS (user left comment/answered question) | BUSY (active in another workdir) | WAITING | DONE
set -euo pipefail
MODE=list; EXCLUDE=","
if [ "${1:-}" = "--next-autonomous-task" ]; then
  MODE=next; shift
  if [ "${1:-}" = "--exclude" ]; then EXCLUDE=",${2:-},"; shift 2; fi   # comma-separated task ids to skip
fi
ROOT="${1:-$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")}"
ME="$(bash "$(dirname "${BASH_SOURCE[0]}")/workspace.sh" name 2>/dev/null || echo main)"

next_of() { case "$1" in
  task) echo spec;; spec) echo plan;; plan) echo code;; code) echo test;;
  test) echo review;; review) echo pr;; pr) echo "pr (open it)";; *) echo "-";; esac; }
file_of() { case "$1" in
  task) echo "";; spec) echo 02-SPEC.md;; plan) echo 03-PLAN.md;; code) echo 04-CODE.md;;
  test) echo 05-TEST.md;; review) echo 06-REVIEW.md;; pr) echo 07-PR.md;; *) echo "";; esac; }
# fm_get <file> <key>: value from the first frontmatter block
fm_get() { awk '/^---[[:space:]]*$/{n++; next} n==1{print} n>=2{exit}' "$1" 2>/dev/null \
  | sed -n -E "s/^$2:[[:space:]]*([^#]*[^#[:space:]])?[[:space:]]*(#.*)?$/\1/p" | head -1; }

# Layout: {root}/superflow/task-{id}.md (task file) and {root}/superflow/tasks/task-{id}/NN-*.md (phases).
scan() { for f in "$ROOT"/superflow/task-*.md; do
  [ -f "$f" ] || continue
  id="$(basename "$f" .md)"; id="${id#task-}"; dir="$ROOT/superflow/tasks/task-$id"
  status="$(fm_get "$f" status)"; branch="$(fm_get "$f" branch)"; title="$(fm_get "$f" title)"
  if [ "$status" = task ]; then pf="$f"; else pf="$dir/$(file_of "$status")"; fi
  if [ -f "$pf" ] && [ -n "$(fm_get "$pf" for-agent)" ]; then
    foragent="$(fm_get "$pf" for-agent)"; msg="$(fm_get "$pf" agent-message)"
  else  # legacy fields in the task file
    appr="$(fm_get "$f" approved)"; needs="$(fm_get "$f" needs-input)"; msg="$(fm_get "$f" input-reason)"
    if [ "$appr" = "true" ] && [ "$needs" = "false" ]; then foragent=true; else foragent=false; fi
  fi
  # claimed by a workdir other than this one? (`workdir:` is set while a workdir works on the task, empty when released)
  claim="$(fm_get "$f" workdir)"; [ "$claim" = "$ME" ] && claim=""
  comments=$(cat "$f" "$dir"/[0-9][0-9]-*.md 2>/dev/null | grep -c '^```comment' || true)
  answered=$(cat "$f" "$dir"/[0-9][0-9]-*.md 2>/dev/null | grep -cE '^A:[[:space:]]*[^[:space:]]' || true)
  if [ "$status" = "done" ]; then class=DONE; why="-"
  elif [ -n "$claim" ]; then class=BUSY; why="active in workdir $claim"
  elif [ "$comments" -gt 0 ] || [ "$answered" -gt 0 ]; then class=COMMENTS; why="$comments comment(s), $answered answered question(s)"
  elif [ "$foragent" = "true" ]; then class=READY; why="for-agent"
  else class=WAITING; why="${msg:-for user}"; fi
  nxt="-"; [ "$class" = "READY" ] && nxt="$(next_of "$status")"
  [ "$class" = "COMMENTS" ] && nxt="redo $status"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$class" "$id" "$status" "$nxt" "$why" "$branch" "$title"
done; }

if [ "$MODE" = list ]; then scan | sort -t$'\t' -k1,1; exit 0; fi

# next: pick the best candidate (see header), emit it as JSON.
pick="$(scan | awk -F'\t' -v ex="$EXCLUDE" '
  BEGIN { split("task spec plan code test review", p, " "); for (i in p) rank[p[i]] = i }
  $1 == "COMMENTS" { step = $3 }
  $1 == "READY"    { step = $4 }
  $1 == "COMMENTS" || $1 == "READY" {
    if (index(ex, "," $2 ",")) next                # excluded by the caller (e.g. cooling down)
    if (!(step in rank)) next                      # pr, done, "-" : never autonomous
    print rank[step] "\t" ($1 == "COMMENTS" ? 1 : 0) "\t" step "\t" $0
  }' | sort -t$'\t' -k1,1nr -k2,2nr -k5,5 | head -1)"
[ -n "$pick" ] || exit 1
printf '%s\n' "$pick" | jq -Rc --arg workdir "$ME" '
  split("\t") as $f
  | { task_id: $f[4], step: $f[2], class: $f[3], status: $f[5], reason: $f[7],
      branch: $f[8], title: $f[9], workdir: $workdir }'

