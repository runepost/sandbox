# shellcheck shell=bash
# Shared helpers for the autonomous runner. Sourced by superagent-* scripts.
# Cron starts jobs with an empty environment; the entrypoint snapshots it here.
[ -f /run/superagent/env ] && . /run/superagent/env

WORKSPACE="${WORKSPACE:-/workspace}"
AUTO_WORKTREE_PATH="${AUTO_WORKTREE_PATH:-.ai/worktrees}"
case "$AUTO_WORKTREE_PATH" in
  /*) WT_ROOT="$AUTO_WORKTREE_PATH" ;;
  *)  WT_ROOT="$WORKSPACE/$AUTO_WORKTREE_PATH" ;;
esac
SUPERFLOW_DIR="${SUPERFLOW_DIR:-$WORKSPACE/.claude/skills/superflow}"
RUN_DIR=/run/superagent
LOG_DIR="${AUTO_LOG_DIR:-/home/agent/.superagent/logs}"
LOCK_TTL=120          # seconds a lock lives without heartbeat (crash safety)
HEARTBEAT=30          # seconds between heartbeats

log() { printf '%s [%s] %s\n' "$(date -Is)" "${WORKTREE:-$$}" "$*"; }
rc()  { redis-cli -h 127.0.0.1 -p "${AUTO_REDIS_PORT:-6379}" "$@"; }
is_draining() { [ -e "$RUN_DIR/draining" ]; }

# ---- locks: Redis SET NX EX, owned by this process (TOKEN), refreshed by a heartbeat ----
TOKEN="$$-$RANDOM$RANDOM-$(date +%s)"
HB_FILE=""; HB_PID=""
LUA_DEL='if redis.call("get",KEYS[1])==ARGV[1] then return redis.call("del",KEYS[1]) else return 0 end'
LUA_EXP='if redis.call("get",KEYS[1])==ARGV[1] then return redis.call("expire",KEYS[1],ARGV[2]) else return 0 end'

_hb_start() {
  [ -n "$HB_PID" ] && return 0
  HB_FILE="$(mktemp "$RUN_DIR/hb.XXXXXX")"
  local parent=$$
  (
    # Stops with its parent, so a killed runner cannot keep its locks alive.
    while kill -0 "$parent" 2>/dev/null; do
      sleep "$HEARTBEAT"
      while read -r k; do rc EVAL "$LUA_EXP" 1 "$k" "$TOKEN" "$LOCK_TTL" >/dev/null 2>&1; done < "$HB_FILE"
    done
  ) &
  HB_PID=$!
}

lock_acquire() {   # lock_acquire <key>
  [ "$(rc SET "$1" "$TOKEN" NX EX "$LOCK_TTL" 2>/dev/null)" = OK ] || return 1
  _hb_start
  printf '%s\n' "$1" >> "$HB_FILE"
}

lock_release() {   # lock_release <key>
  rc EVAL "$LUA_DEL" 1 "$1" "$TOKEN" >/dev/null 2>&1 || true
  if [ -n "$HB_FILE" ]; then
    grep -vxF "$1" "$HB_FILE" > "$HB_FILE.n" 2>/dev/null || true
    mv -f "$HB_FILE.n" "$HB_FILE"
  fi
}

locks_release_all() {
  local keys=() k
  [ -n "$HB_FILE" ] && mapfile -t keys < "$HB_FILE"
  [ -n "$HB_PID" ] && kill "$HB_PID" 2>/dev/null
  for k in "${keys[@]}"; do lock_release "$k"; done
  [ -n "$HB_FILE" ] && rm -f "$HB_FILE" "$HB_FILE.n"
  return 0
}

# ---- harness slots: slot:<harness>:<n> for n in 1..AUTO_<HARNESS>_PARALLEL ----
parallel_of() {
  local v="AUTO_$(printf '%s' "$1" | tr a-z A-Z)_PARALLEL"
  echo "${!v:-1}"
}

# run_harness <claude|opencode|copilot|pi> [model]
# Runs $PROMPT in the current worktree. Returns 75 (nothing started) when the harness
# is disabled (PARALLEL=0) or all its slots are busy; otherwise the harness exit code.
# Extra CLI flags: AUTO_<HARNESS>_ARGS (e.g. AUTO_CLAUDE_ARGS="--max-turns 200").
run_harness() {
  local h="$1" model="${2:-}" n i slot="" extra cmd=()
  n="$(parallel_of "$h")"
  for ((i = 1; i <= n; i++)); do
    lock_acquire "slot:$h:$i" && { slot="slot:$h:$i"; break; }
  done
  if [ -z "$slot" ]; then log "skip: no free $h slot (AUTO_$(printf '%s' "$h" | tr a-z A-Z)_PARALLEL=$n)"; return 75; fi

  local v="AUTO_$(printf '%s' "$h" | tr a-z A-Z)_ARGS"; extra="${!v:-}"
  case "$h" in
    claude)   cmd=(claude -p "$PROMPT" --dangerously-skip-permissions ${model:+--model "$model"}) ;;
    opencode) cmd=(opencode run ${model:+--model "$model"} "$PROMPT") ;;
    copilot)  cmd=(copilot -p "$PROMPT" --allow-all-tools ${model:+--model "$model"}) ;;
    pi)       cmd=(pi -p "$PROMPT" ${model:+--model "$model"}) ;;
    *) log "unknown harness: $h"; lock_release "$slot"; return 2 ;;
  esac
  # shellcheck disable=SC2206
  [ -n "$extra" ] && cmd+=($extra)

  mkdir -p "$LOG_DIR/$WORKTREE"
  local out="$LOG_DIR/$WORKTREE/$TASK_ID-$STEP-$(date +%Y%m%dT%H%M%S).log" status
  log "start: $h${model:+ ($model)} $PROMPT -> $out"
  "${cmd[@]}" > "$out" 2>&1 < /dev/null; status=$?
  log "end: $h exit=$status"
  lock_release "$slot"
  return "$status"
}
